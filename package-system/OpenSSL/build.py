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

    configure_options = [
        CONFIGURE_TARGETS[target],
        "no-shared",
        "no-module",
        "no-pinshared",
        "no-zlib",
        "no-brotli",
        "no-zstd",
        "--libdir=lib",
    ]

    if not is_windows:
        configure_options.extend(["--prefix=/usr/local", "--openssldir=/etc/ssl"])
    if is_cross_build:
        configure_options.append("no-apps")

    if is_emscripten:
        arch_flag = f"-m{target.removeprefix('emscripten-w')}"
        build_env.update(CC="emcc", CXX="em++", AR="emar", RANLIB="emranlib")
        configure_options.extend(["no-asm", "no-dso", "no-tests", arch_flag])

    if target in APPLE_TARGETS:
        sdk, minimum_version, _ = APPLE_TARGETS[target]
        sdk_path = subprocess.check_output(
            ["xcrun", "--sdk", sdk, "--show-sdk-path"], text=True
        ).strip()
        configure_options.extend(["-isysroot", sdk_path])

        if target == "mac-a64":
            build_env["MACOSX_DEPLOYMENT_TARGET"] = minimum_version
        else:
            build_env.pop("MACOSX_DEPLOYMENT_TARGET", None)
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

        # Configure uses the numeric API macro to select the matching Clang driver.
        configure_options.append(
            f"CPPFLAGS=-U__ANDROID_API__ -D__ANDROID_API__={ANDROID_API}"
        )

    configure_command = ["perl", str(source_dir / "Configure"), *configure_options]
    subprocess.run(configure_command, cwd=build_dir, env=build_env, check=True)
    subprocess.run(build_command, cwd=build_dir, env=build_env, check=True)

    if not is_cross_build:
        # The Perl harness can run tests in parallel without a jobserver for nested builds.
        build_env.setdefault("HARNESS_JOBS", jobs)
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

    for pc_file in (install_dir / "lib/pkgconfig").glob("*.pc"):
        content = pc_file.read_text(encoding="utf-8")
        relocatable_content = re.sub(
            r"(?m)^prefix=.*$", "prefix=${pcfiledir}/../..", content
        )
        pc_file.write_text(relocatable_content, encoding="utf-8")


if __name__ == "__main__":
    target = sys.argv[1]
    temp_dir = Path(os.environ["TEMP_FOLDER"])
    install_dir = Path(os.environ["TARGET_INSTALL_ROOT"])
    build(target, temp_dir, install_dir)
