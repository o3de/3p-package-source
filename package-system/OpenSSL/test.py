#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

import json
import os
import re
import subprocess
import sys
from pathlib import Path

from shared import (
    ANDROID_ABIS,
    ANDROID_API,
    APPLE_TARGETS,
    CONFIGURE_TARGETS,
    emscripten_cmake_options,
)

RECIPE_DIR = Path(__file__).resolve().parent


def verify_static_libraries(install_dir: Path, is_windows: bool) -> None:
    archive_suffix = ".lib" if is_windows else ".a"
    expected = {f"lib/libcrypto{archive_suffix}", f"lib/libssl{archive_suffix}"}
    library_suffixes = {".a", ".lib", ".dll", ".dylib", ".so"}
    libraries = {
        path.relative_to(install_dir).as_posix()
        for path in install_dir.rglob("*")
        if (path.suffix.lower() in library_suffixes or ".so." in path.name)
        and path.is_file()
    }
    if libraries != expected:
        raise SystemExit(
            f"Expected only {', '.join(sorted(expected))} in {install_dir}.\n"
            f"Found {', '.join(sorted(libraries)) or 'no libraries'}."
        )


def verify_apple_binary(target: str, binary: Path) -> None:
    _, minimum_version, expected_platform = APPLE_TARGETS[target]
    subprocess.run(["xcrun", "lipo", binary, "-verify_arch", "arm64"], check=True)

    metadata = subprocess.check_output(
        ["xcrun", "vtool", "-show-build", binary], text=True
    )
    platform_matches = re.search(
        rf"(?m)^\s*platform\s+{expected_platform}\s*$", metadata
    )
    minimum_version_matches = re.search(
        rf"(?m)^\s*minos\s+{re.escape(minimum_version)}(?:\.0)?\s*$",
        metadata,
    )
    if not platform_matches or not minimum_version_matches:
        raise SystemExit(f"{binary} has unexpected deployment metadata:\n{metadata}")


def verify_elf_binary(target: str, binary: Path) -> None:
    metadata = subprocess.check_output(
        ["readelf", "-W", "-h", "-l", "-d", "-V", binary], text=True
    )
    expected_machine = (
        "AArch64" if target.endswith("-a64") else "Advanced Micro Devices X86-64"
    )
    if not re.search(rf"(?m)^\s*Machine:\s*{expected_machine}\s*$", metadata):
        raise SystemExit(f"{binary} is expected to target {expected_machine}.")

    unexpected_dependency = re.search(
        r"Shared library: \[lib(?:ssl|crypto|z|zstd|brotli[^.]*)\.so",
        metadata,
    )
    if unexpected_dependency:
        raise SystemExit(
            f"{binary} has an unexpected shared library dependency.\n{metadata}"
        )

    if target.startswith("linux-"):
        glibc_versions = re.findall(r"GLIBC_(\d+)\.(\d+)", metadata)
        if any((int(major), int(minor)) > (2, 35) for major, minor in glibc_versions):
            raise SystemExit(
                f"{binary} exceeds the Ubuntu 22.04 glibc baseline.\n{metadata}"
            )

    if target in ANDROID_ABIS:
        alignments = re.findall(r"(?m)^\s*LOAD\s+.*\s+(0x[0-9a-fA-F]+)\s*$", metadata)
        if not alignments or any(
            int(alignment, 16) < 16 * 1024 for alignment in alignments
        ):
            raise SystemExit(f"{binary} does not have 16 KB load segment alignment.")


def verify_windows_binary(target: str, binary: Path) -> None:
    architecture = target.removeprefix("windows-")
    expected_machine = {"x64": "8664", "a64": "AA64"}[architecture]
    headers = subprocess.check_output(["dumpbin", "/headers", binary], text=True)
    if not re.search(rf"(?im)^\s*{expected_machine}\s+machine\b", headers):
        raise SystemExit(f"{binary} does not target {target}.")


def test_package(target: str, temp_dir: Path, package_root: Path) -> None:
    recipe = json.loads((RECIPE_DIR / "build_config.json").read_text(encoding="utf-8"))
    version = recipe["package_version"].split("-")[0]
    is_windows = target.startswith("windows-")
    can_run_tests = not target.startswith(("ios-", "android-"))
    is_elf_target = target.startswith(("linux-", "android-"))

    verify_static_libraries(package_root / "OpenSSL", is_windows)

    configure_options = [
        "-G",
        "Ninja",
        f"-DOPENSSL_PACKAGE_ROOT={package_root.as_posix()}",
        f"-DEXPECTED_OPENSSL_VERSION={version}",
    ]

    if target in APPLE_TARGETS:
        sdk, minimum_version, _ = APPLE_TARGETS[target]
        configure_options.extend(
            [
                f"-DCMAKE_OSX_SYSROOT={sdk}",
                "-DCMAKE_OSX_ARCHITECTURES=arm64",
                f"-DCMAKE_OSX_DEPLOYMENT_TARGET={minimum_version}",
            ]
        )
        if target.startswith("ios-"):
            configure_options.append("-DCMAKE_SYSTEM_NAME=iOS")

    if target in ANDROID_ABIS:
        ndk = Path(os.environ["ANDROID_NDK_ROOT"]).resolve()
        toolchain = ndk / "build/cmake/android.toolchain.cmake"
        configure_options.extend(
            [
                f"-DCMAKE_TOOLCHAIN_FILE={toolchain.as_posix()}",
                f"-DANDROID_ABI={ANDROID_ABIS[target]}",
                f"-DANDROID_PLATFORM=android-{ANDROID_API}",
            ]
        )

    if target.startswith("emscripten-w"):
        arch_flag = f"-m{target.removeprefix('emscripten-w')}"
        configure_options.extend(
            [
                *emscripten_cmake_options(os.environ),
                f"-DCMAKE_C_FLAGS={arch_flag}",
            ]
        )

    if is_elf_target:
        configure_options.append("-DOPENSSL_TEST_SHARED=ON")

    configurations = ("Release", "Debug") if is_windows else ("Release",)
    for configuration in configurations:
        smoke_dir = temp_dir / "build" / "smoke" / configuration
        configure_command = [
            "cmake",
            "-S",
            RECIPE_DIR / "test",
            "-B",
            smoke_dir,
            f"-DCMAKE_BUILD_TYPE={configuration}",
            *configure_options,
        ]
        subprocess.run(configure_command, check=True)
        subprocess.run(["cmake", "--build", smoke_dir], check=True)

        if can_run_tests:
            subprocess.run(
                ["ctest", "--test-dir", smoke_dir, "--output-on-failure"], check=True
            )

        if is_elf_target:
            verify_elf_binary(target, smoke_dir / "libopenssl_shared_smoke.so")

        executable = Path(
            (smoke_dir / "smoke-executable.txt").read_text(encoding="utf-8")
        )
        if target in APPLE_TARGETS:
            verify_apple_binary(target, executable)
        elif is_windows:
            verify_windows_binary(target, executable)
        elif target.startswith("linux-"):
            verify_elf_binary(target, executable)


if __name__ == "__main__":
    target = sys.argv[1]
    if target not in CONFIGURE_TARGETS:
        raise SystemExit(f"Unsupported OpenSSL target: {target}")

    temp_dir = Path(os.environ["TEMP_FOLDER"])
    package_root = Path(os.environ["PACKAGE_ROOT"])
    test_package(target, temp_dir, package_root)
