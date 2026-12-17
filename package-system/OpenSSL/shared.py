#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

from collections.abc import Mapping
from pathlib import Path

CONFIGURE_TARGETS = {
    "android-a64": "android-arm64",
    "android-x64": "android-x86_64",
    "emscripten-w32": "linux-generic32",
    "emscripten-w64": "linux-generic64",
    "ios-a64": "ios64-xcrun",
    "ios-simulator-a64": "iossimulator-arm64-xcrun",
    "linux-a64": "linux-aarch64",
    "linux-x64": "linux-x86_64",
    "mac-a64": "darwin64-arm64",
    "windows-x64": "VC-WIN64A",
}

APPLE_TARGETS = {
    "ios-a64": ("iphoneos", "14.0", "IOS"),
    "ios-simulator-a64": ("iphonesimulator", "14.0", "IOSSIMULATOR"),
    "mac-a64": ("macosx", "15.0", "MACOS"),
}

ANDROID_ABIS = {"android-a64": "arm64-v8a", "android-x64": "x86_64"}
ANDROID_API = "24"


def emscripten_cmake_options(env: Mapping[str, str]) -> list[str]:
    emsdk = Path(env["EMSDK"]).resolve()
    toolchain = emsdk / "upstream/emscripten/cmake/Modules/Platform/Emscripten.cmake"
    node = Path(env["EMSDK_NODE"]).resolve()
    return [
        f"-DCMAKE_TOOLCHAIN_FILE={toolchain.as_posix()}",
        f"-DCMAKE_CROSSCOMPILING_EMULATOR={node.as_posix()}",
    ]
