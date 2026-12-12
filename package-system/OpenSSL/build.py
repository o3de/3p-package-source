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
import tempfile
from datetime import datetime, timezone
from pathlib import Path

from shared import (
    ANDROID_ABIS,
    ANDROID_API,
    APPLE_TARGETS,
    CONFIGURE_TARGETS,
    emscripten_cmake_options,
)

CODECS = ("brotli", "zlib", "zstd")


def source_date_epoch(source_dir: Path) -> str:
    version_file = source_dir / "VERSION.dat"
    version = version_file.read_text(encoding="utf-8")
    release = re.search(r'^RELEASE_DATE="([^"]+)"$', version, re.MULTILINE)
    if not release:
        raise SystemExit(f"Missing RELEASE_DATE in {version_file}")

    midnight = datetime.strptime(release[1], "%d %b %Y").replace(tzinfo=timezone.utc)
    return str(int(midnight.timestamp()))


def build_dependencies(
    build_dir: Path,
    install_dir: Path,
    options: list[str],
    env: dict[str, str],
) -> list[Path]:
    source = Path(__file__).resolve().parent / "dependencies"
    component = "Dependencies"
    subprocess.run(
        [
            "cmake",
            "-S",
            str(source),
            "-B",
            str(build_dir),
            "-G",
            "Ninja",
            "-DCMAKE_BUILD_TYPE=Release",
            *options,
        ],
        env=env,
        check=True,
    )
    subprocess.run(["cmake", "--build", str(build_dir)], env=env, check=True)
    subprocess.run(
        [
            "cmake",
            "--install",
            str(build_dir),
            "--prefix",
            str(install_dir),
            "--component",
            component,
        ],
        env=env,
        check=True,
    )

    manifest = build_dir / f"install_manifest_{component}.txt"
    installed_files = map(Path, manifest.read_text(encoding="utf-8").splitlines())
    lib_dir = (install_dir / "lib").resolve()
    archives = sorted(
        path
        for path in installed_files
        if path.suffix in (".a", ".lib") and path.parent.resolve() == lib_dir
    )
    if not archives:
        raise SystemExit(f"No dependency archives listed in {manifest}.")
    return archives


def embed_dependencies(
    target: str, lib_dir: Path, dependencies: list[Path], env: dict[str, str]
) -> None:
    is_windows = target.startswith("windows-")
    suffix = ".lib" if is_windows else ".a"
    libcrypto = lib_dir / f"libcrypto{suffix}"
    archives = [libcrypto, *dependencies]

    with tempfile.TemporaryDirectory(dir=lib_dir) as temp_dir:
        merge_dir = Path(temp_dir)
        output = merge_dir / f"libcrypto-merged{suffix}"
        if is_windows:
            # llvm-lib preserves same-named object files from Brotli's encoder and decoder.
            subprocess.run(
                ["llvm-lib", f"/OUT:{output}", *archives], env=env, check=True
            )
        elif target in APPLE_TARGETS:
            sdk, _, _ = APPLE_TARGETS[target]
            subprocess.run(
                ["xcrun", "--sdk", sdk, "libtool", "-static", "-o", output, *archives],
                env=env,
                check=True,
            )
        else:
            # GNU ar's MRI parser splits paths on spaces, even inside quotes.
            for archive in archives:
                shutil.copyfile(archive, merge_dir / archive.name)
            add_archives = [f"ADDLIB {archive.name}" for archive in archives]
            script = "\n".join(
                [f"CREATE {output.name}", *add_archives, "SAVE", "END", ""]
            )
            archiver = env.get("AR") or ("llvm-ar" if target in ANDROID_ABIS else "ar")
            subprocess.run(
                [archiver, "-M"],
                cwd=merge_dir,
                input=script,
                text=True,
                env=env,
                check=True,
            )
        output.replace(libcrypto)


def configure_toolchain(
    target: str, env: dict[str, str]
) -> tuple[list[str], list[str]]:
    if target.startswith("emscripten-w"):
        arch_flag = f"-m{target.removeprefix('emscripten-w')}"
        env.update(CC="emcc", CXX="em++", AR="emar", RANLIB="emranlib")
        return ["no-asm", "no-dso", "no-tests", arch_flag], [
            *emscripten_cmake_options(env),
            f"-DCMAKE_C_FLAGS=-pthread {arch_flag}",
            f"-DCMAKE_CXX_FLAGS=-pthread {arch_flag}",
        ]

    if target in APPLE_TARGETS:
        sdk, minimum_version, _ = APPLE_TARGETS[target]
        sdk_path = subprocess.check_output(
            ["xcrun", "--sdk", sdk, "--show-sdk-path"], text=True
        ).strip()
        openssl_options = ["-isysroot", sdk_path]
        cmake_options = [
            f"-DCMAKE_OSX_SYSROOT={sdk_path}",
            "-DCMAKE_OSX_ARCHITECTURES=arm64",
            f"-DCMAKE_OSX_DEPLOYMENT_TARGET={minimum_version}",
        ]

        if sdk == "macosx":
            env["MACOSX_DEPLOYMENT_TARGET"] = minimum_version
        else:
            env.pop("MACOSX_DEPLOYMENT_TARGET", None)
            cmake_options.append("-DCMAKE_SYSTEM_NAME=iOS")
            minimum_version_flag = (
                "-miphoneos-version-min"
                if sdk == "iphoneos"
                else "-mios-simulator-version-min"
            )
            openssl_options.append(f"{minimum_version_flag}={minimum_version}")

        env.pop("CC", None)
        return openssl_options, cmake_options

    if target in ANDROID_ABIS:
        ndk = Path(env["ANDROID_NDK_ROOT"]).resolve()
        ndk_host = {"Linux": "linux-x86_64", "Darwin": "darwin-x86_64"}[
            platform.system()
        ]
        tools_dir = ndk / "toolchains/llvm/prebuilt" / ndk_host / "bin"

        env["ANDROID_NDK_ROOT"] = str(ndk)
        env["PATH"] = f"{tools_dir}{os.pathsep}{env['PATH']}"
        env.pop("CC", None)

        # Configure uses the numeric API macro to select the matching Clang driver.
        return [f"CPPFLAGS=-U__ANDROID_API__ -D__ANDROID_API__={ANDROID_API}"], [
            f"-DCMAKE_TOOLCHAIN_FILE={ndk / 'build/cmake/android.toolchain.cmake'}",
            f"-DANDROID_ABI={ANDROID_ABIS[target]}",
            f"-DANDROID_PLATFORM=android-{ANDROID_API}",
        ]

    return [], []


def build_openssl(
    target: str,
    temp_dir: Path,
    install_dir: Path,
    dependency_install: Path,
    toolchain_options: list[str],
    env: dict[str, str],
) -> None:
    build_dir = temp_dir / "build"
    is_windows = target.startswith("windows-")
    is_cross_build = target.startswith(("emscripten-w", "ios-", "android-"))

    jobs = str(os.cpu_count() or 1)
    make = ["nmake", "/NOLOGO"] if is_windows else ["make"]
    build_command = make if is_windows else [*make, "-j", jobs]

    configure_options = [
        CONFIGURE_TARGETS[target],
        "no-shared",
        "no-module",
        "no-pinshared",
        *(f"enable-{codec}" for codec in CODECS),
        "--libdir=lib",
    ]
    if not is_windows:
        configure_options.extend(
            ["--prefix=/usr/local", "--openssldir=/etc/ssl", "LIBS=-lm"]
        )
    if is_cross_build:
        configure_options.append("no-apps")
    configure_options.extend(toolchain_options)

    dependency_include = dependency_install / "include"
    dependency_lib = dependency_install / "lib"
    configure_options.extend(
        f"--with-{codec}-include={dependency_include.as_posix()}" for codec in CODECS
    )
    if is_windows:
        configure_options.extend(["--with-zlib-lib=z.lib", "--with-zstd-lib=zstd.lib"])
        env["LIB"] = os.pathsep.join(
            filter(None, (str(dependency_lib), env.get("LIB")))
        )
    else:
        configure_options.extend(
            f"--with-{codec}-lib={dependency_lib.as_posix()}" for codec in CODECS
        )

    configure_command = ["perl", temp_dir / "src/Configure", *configure_options]
    subprocess.run(configure_command, cwd=build_dir, env=env, check=True)
    subprocess.run(build_command, cwd=build_dir, env=env, check=True)

    if not is_cross_build:
        # The Perl harness can run tests in parallel without a jobserver for nested builds.
        env.setdefault("HARNESS_JOBS", jobs)
        if not is_windows:
            # The upstream CMake smoke test links the codecs by name.
            env["LIBRARY_PATH"] = os.pathsep.join(
                filter(None, (str(dependency_lib), env.get("LIBRARY_PATH")))
            )
        subprocess.run([*make, "test"], cwd=build_dir, env=env, check=True)

    if is_windows:
        install_command = [
            *make,
            "install_sw",
            f"INSTALLTOP={install_dir}",
            f"MODULESDIR={install_dir / 'lib/ossl-modules'}",
        ]
        subprocess.run(install_command, cwd=build_dir, env=env, check=True)
    else:
        staging_dir = build_dir / "stage"
        install_command = [*make, "install_sw", f"DESTDIR={staging_dir}"]
        subprocess.run(install_command, cwd=build_dir, env=env, check=True)
        shutil.copytree(
            staging_dir / "usr" / "local",
            install_dir,
            dirs_exist_ok=True,
        )


def write_license_file(source: Path, notices_dir: Path, destination: Path) -> None:
    licenses = [source.read_text(encoding="utf-8").rstrip()]
    licenses.extend(
        (notices_dir / codec / "LICENSE").read_text(encoding="utf-8").rstrip()
        for codec in CODECS
    )
    xxhash_copyright = "Copyright (c) Yann Collet - Meta Platforms, Inc"
    licenses.append(xxhash_copyright)
    destination.write_text("\n\n".join(licenses) + "\n", encoding="utf-8")


def relocate_pkg_config(pkg_config_dir: Path, archives: list[Path]) -> None:
    embedded_flags = {
        f"-l{archive.stem.removeprefix('lib')}"
        if archive.suffix == ".a"
        else archive.name
        for archive in archives
    }
    flag_pattern = "|".join(re.escape(flag) for flag in sorted(embedded_flags))
    embedded_link_flag = re.compile(rf"\s+(?:{flag_pattern})(?=\s|$)")
    for pc_file in pkg_config_dir.glob("*.pc"):
        lines = []
        for line in pc_file.read_text(encoding="utf-8").splitlines():
            if line.startswith("prefix="):
                line = "prefix=${pcfiledir}/../.."
            elif pc_file.name == "libcrypto.pc" and line.startswith("Libs.private:"):
                line = embedded_link_flag.sub("", line)
            lines.append(line)
        pc_file.write_text("\n".join(lines) + "\n", encoding="utf-8")


def build(target: str, temp_dir: Path, install_dir: Path) -> None:
    if target not in CONFIGURE_TARGETS:
        raise SystemExit(f"Unsupported OpenSSL target: {target}")

    env = os.environ.copy()
    env["SOURCE_DATE_EPOCH"] = source_date_epoch(temp_dir / "src")
    build_dir = temp_dir / "build"
    dependency_install = build_dir / "dependencies-install"
    openssl_options, cmake_options = configure_toolchain(target, env)
    archives = build_dependencies(
        build_dir / "dependencies-build", dependency_install, cmake_options, env
    )
    build_openssl(
        target, temp_dir, install_dir, dependency_install, openssl_options, env
    )

    lib_dir = install_dir / "lib"
    embed_dependencies(target, lib_dir, archives, env)
    for obsolete_directory in (lib_dir / "cmake", lib_dir / "dependencies"):
        if obsolete_directory.is_dir():
            shutil.rmtree(obsolete_directory)

    write_license_file(
        temp_dir / "src/LICENSE.txt",
        dependency_install / "licenses",
        install_dir / "LICENSE.txt",
    )
    relocate_pkg_config(lib_dir / "pkgconfig", archives)


if __name__ == "__main__":
    target = sys.argv[1]
    temp_dir = Path(os.environ["TEMP_FOLDER"])
    install_dir = Path(os.environ["TARGET_INSTALL_ROOT"])
    build(target, temp_dir, install_dir)
