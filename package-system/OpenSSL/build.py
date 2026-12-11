#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

import os
import platform
import re
import shutil
import subprocess
import sys
from pathlib import Path

from shared import ANDROID_ABIS, ANDROID_API, APPLE_TARGETS, CONFIGURE_TARGETS


def build_dependencies(
    build_dir: Path, cmake: list[str], options: list[str], env: dict[str, str]
) -> Path:
    source = Path(__file__).resolve().parent / "dependencies"
    dependency_build = build_dir / "dependencies-build"
    install_dir = build_dir / "dependencies-install"
    subprocess.run(
        [
            *cmake,
            "-S",
            str(source),
            "-B",
            str(dependency_build),
            "-G",
            "Ninja",
            "-DCMAKE_BUILD_TYPE=Release",
            *options,
        ],
        env=env,
        check=True,
    )
    subprocess.run(["cmake", "--build", str(dependency_build)], env=env, check=True)
    subprocess.run(
        [
            "cmake",
            "--install",
            str(dependency_build),
            "--prefix",
            str(install_dir),
            "--component",
            "Dependencies",
        ],
        env=env,
        check=True,
    )
    return install_dir


def build(target: str, temp_dir: Path, install_dir: Path) -> None:
    source_dir = temp_dir / "src"
    build_dir = temp_dir / "build"
    is_windows = target.startswith("windows-")
    is_emscripten = target.startswith("emscripten-w")
    is_cross_build = is_emscripten or target.startswith(("ios-", "android-"))

    jobs = str(os.cpu_count() or 1)
    make = ["nmake", "/NOLOGO"] if is_windows else ["make"]
    build_command = make if is_windows else [*make, "-j", jobs]
    build_env = os.environ.copy()
    dependency_cmake = ["cmake"]
    dependency_options = []

    configure_options = [
        CONFIGURE_TARGETS[target],
        "no-shared",
        "no-module",
        "no-pinshared",
        "zlib",
        "enable-brotli",
        "enable-zstd",
        "--libdir=lib",
    ]

    if not is_windows:
        configure_options.extend(
            ["--prefix=/usr/local", "--openssldir=/etc/ssl", "LIBS=-lm"]
        )
    if is_cross_build:
        configure_options.append("no-apps")

    if is_emscripten:
        arch_flag = f"-m{target.removeprefix('emscripten-w')}"
        build_env.update(CC="emcc", CXX="em++", AR="emar", RANLIB="emranlib")
        configure_options.extend(["no-asm", "no-dso", "no-tests", arch_flag])
        dependency_cmake = ["emcmake", "cmake"]
        dependency_options.extend(
            [
                f"-DCMAKE_C_FLAGS=-pthread {arch_flag}",
                f"-DCMAKE_CXX_FLAGS=-pthread {arch_flag}",
            ]
        )

    if target in APPLE_TARGETS:
        sdk, minimum_version, _ = APPLE_TARGETS[target]
        sdk_path = subprocess.check_output(
            ["xcrun", "--sdk", sdk, "--show-sdk-path"], text=True
        ).strip()
        configure_options.extend(["-isysroot", sdk_path])
        dependency_options.extend(
            [
                f"-DCMAKE_OSX_SYSROOT={sdk_path}",
                "-DCMAKE_OSX_ARCHITECTURES=arm64",
                f"-DCMAKE_OSX_DEPLOYMENT_TARGET={minimum_version}",
            ]
        )

        if target == "mac-a64":
            build_env["MACOSX_DEPLOYMENT_TARGET"] = minimum_version
        else:
            build_env.pop("MACOSX_DEPLOYMENT_TARGET", None)
            dependency_options.append("-DCMAKE_SYSTEM_NAME=iOS")
            minimum_version_flag = (
                "-miphoneos-version-min"
                if sdk == "iphoneos"
                else "-mios-simulator-version-min"
            )
            configure_options.append(f"{minimum_version_flag}={minimum_version}")

        build_env.pop("CC", None)

    if target in ANDROID_ABIS:
        ndk = Path(build_env["ANDROID_NDK_ROOT"]).resolve()
        ndk_host = {"Linux": "linux-x86_64", "Darwin": "darwin-x86_64"}[
            platform.system()
        ]
        tools_dir = ndk / "toolchains/llvm/prebuilt" / ndk_host / "bin"

        build_env["ANDROID_NDK_ROOT"] = str(ndk)
        build_env["PATH"] = f"{tools_dir}{os.pathsep}{build_env['PATH']}"
        build_env.pop("CC", None)
        dependency_options.extend(
            [
                f"-DCMAKE_TOOLCHAIN_FILE={ndk / 'build/cmake/android.toolchain.cmake'}",
                f"-DANDROID_ABI={ANDROID_ABIS[target]}",
                f"-DANDROID_PLATFORM=android-{ANDROID_API}",
            ]
        )

        # Configure uses the numeric API macro to select the matching Clang driver.
        configure_options.append(
            f"CPPFLAGS=-U__ANDROID_API__ -D__ANDROID_API__={ANDROID_API}"
        )

    dependency_install = build_dependencies(
        build_dir, dependency_cmake, dependency_options, build_env
    )
    dependency_include = dependency_install / "include"
    dependency_lib = dependency_install / "lib"
    configure_options.extend(
        [
            f"--with-brotli-include={dependency_include.as_posix()}",
            f"--with-zlib-include={dependency_include.as_posix()}",
            f"--with-zstd-include={dependency_include.as_posix()}",
        ]
    )
    if is_windows:
        configure_options.extend(["--with-zlib-lib=z.lib", "--with-zstd-lib=zstd.lib"])
        build_env["LIB"] = os.pathsep.join(
            filter(None, (str(dependency_lib), build_env.get("LIB")))
        )
    else:
        configure_options.extend(
            [
                f"--with-brotli-lib={dependency_lib.as_posix()}",
                f"--with-zlib-lib={dependency_lib.as_posix()}",
                f"--with-zstd-lib={dependency_lib.as_posix()}",
            ]
        )

    configure_command = ["perl", str(source_dir / "Configure"), *configure_options]
    subprocess.run(configure_command, cwd=build_dir, env=build_env, check=True)
    subprocess.run(build_command, cwd=build_dir, env=build_env, check=True)

    if not is_cross_build:
        # The Perl harness can run tests in parallel without a jobserver for nested builds.
        build_env.setdefault("HARNESS_JOBS", jobs)
        if not is_windows:
            # The upstream CMake smoke test links the codecs by name.
            build_env["LIBRARY_PATH"] = os.pathsep.join(
                filter(None, (str(dependency_lib), build_env.get("LIBRARY_PATH")))
            )
        subprocess.run([*make, "test"], cwd=build_dir, env=build_env, check=True)

    if is_windows:
        install_command = [
            *make,
            "install_sw",
            f"INSTALLTOP={install_dir}",
            f"MODULESDIR={install_dir / 'lib/ossl-modules'}",
        ]
        subprocess.run(install_command, cwd=build_dir, env=build_env, check=True)
    else:
        staging_dir = build_dir / "stage"
        install_command = [*make, "install_sw", f"DESTDIR={staging_dir}"]
        subprocess.run(install_command, cwd=build_dir, env=build_env, check=True)
        shutil.copytree(staging_dir / "usr/local", install_dir, dirs_exist_ok=True)

    # The package ships its own FindOpenSSL.cmake.
    upstream_cmake_export = install_dir / "lib/cmake"
    if upstream_cmake_export.is_dir():
        shutil.rmtree(upstream_cmake_export)

    shutil.copytree(dependency_lib, install_dir / "lib/dependencies", dirs_exist_ok=True)

    # Keep the codec notices in the license file referenced by the package manifest.
    licenses = [(source_dir / "LICENSE.txt").read_text(encoding="utf-8").rstrip()]
    for codec, notice in (
        ("brotli", "Brotli (MIT)"),
        ("zlib", "zlib (Zlib)"),
        (
            "zstd",
            "Zstandard (BSD-3-Clause)\n"
            "Includes xxHash. Copyright (c) Yann Collet - Meta Platforms, Inc",
        ),
    ):
        license_file = dependency_install / "licenses" / codec / "LICENSE"
        licenses.append(
            f"{notice}\n\n{license_file.read_text(encoding='utf-8').rstrip()}"
        )
    (install_dir / "LICENSE.txt").write_text(
        "\n\n".join(licenses) + "\n", encoding="utf-8"
    )

    for pc_file in (install_dir / "lib/pkgconfig").glob("*.pc"):
        content = pc_file.read_text(encoding="utf-8")
        relocatable_content = re.sub(
            r"(?m)^prefix=.*$", "prefix=${pcfiledir}/../..", content
        )
        if pc_file.name == "libcrypto.pc":
            relocatable_content = relocatable_content.replace(
                "Libs.private:", "Libs.private: -L${libdir}/dependencies"
            )
        pc_file.write_text(relocatable_content, encoding="utf-8")


if __name__ == "__main__":
    target = sys.argv[1]
    temp_dir = Path(os.environ["TEMP_FOLDER"])
    install_dir = Path(os.environ["TARGET_INSTALL_ROOT"])
    build(target, temp_dir, install_dir)
