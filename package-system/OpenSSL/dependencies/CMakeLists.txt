#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

cmake_minimum_required(VERSION 3.21...3.25)
project(OpenSSLDependencies LANGUAGES C)

include(FetchContent)

# Keep these settings when dependencies define their own CMake options.
set(CMAKE_POLICY_DEFAULT_CMP0077 NEW)
set(CMAKE_POLICY_DEFAULT_CMP0126 NEW)
set(BUILD_SHARED_LIBS OFF)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
if (MSVC)
    set(CMAKE_MSVC_RUNTIME_LIBRARY MultiThreaded)
    add_compile_options($<$<COMPILE_LANGUAGE:C>:/Zl>)
endif()

set(BROTLI_BUILD_TOOLS OFF)
FetchContent_Declare(brotli
    URL https://github.com/google/brotli/archive/refs/tags/v1.2.1.tar.gz
    URL_HASH SHA256=98d35d11a78dc453aebb7d10c3748f3f73ff78c8267c0dc697b8631f67bf7e8f
)

set(ZLIB_BUILD_SHARED OFF)
set(ZLIB_BUILD_TESTING OFF)
set(ZLIB_INSTALL OFF)
FetchContent_Declare(zlib
    URL https://github.com/madler/zlib/releases/download/v1.4/zlib-1.4.tar.gz
    URL_HASH SHA256=02dd159783677a749c04adbdd02b55b8a2bcc7e054f51b76b549199a916ad584
)

set(ZSTD_BUILD_SHARED OFF)
set(ZSTD_BUILD_PROGRAMS OFF)
set(ZSTD_BUILD_TESTS OFF)
set(ZSTD_BUILD_DICTBUILDER ON)
set(ZSTD_LEGACY_LEVEL 4)
set(ZSTD_LEGACY_SUPPORT ON)
if (EMSCRIPTEN)
    set(ZSTD_MULTITHREAD_SUPPORT OFF)
else()
    set(ZSTD_MULTITHREAD_SUPPORT ON)
endif()
FetchContent_Declare(zstd
    URL https://github.com/meta/zstd/releases/download/v1.6.0/zstd-1.6.0.tar.gz
    URL_HASH SHA256=2ba599ae2a257976278e7e71e998433a387bfd18aa7b78678229fd5d84f5e9b8
    SOURCE_SUBDIR build/cmake
)

FetchContent_MakeAvailable(brotli zlib zstd)

set_target_properties(zlibstatic PROPERTIES
    ARCHIVE_OUTPUT_NAME z
    PUBLIC_HEADER "${zlib_BINARY_DIR}/zconf.h;${zlib_SOURCE_DIR}/zlib.h"
)
set_target_properties(libzstd_static PROPERTIES ARCHIVE_OUTPUT_NAME zstd)
install(
    TARGETS brotlicommon brotlidec brotlienc zlibstatic libzstd_static
    COMPONENT Dependencies
    ARCHIVE DESTINATION lib
    PUBLIC_HEADER DESTINATION include
)
install(
    DIRECTORY "${brotli_SOURCE_DIR}/c/include/brotli"
    DESTINATION include
    COMPONENT Dependencies
)
install(
    FILES
        "${zstd_SOURCE_DIR}/lib/zstd.h"
        "${zstd_SOURCE_DIR}/lib/zstd_errors.h"
    DESTINATION include
    COMPONENT Dependencies
)

install(
    FILES "${brotli_SOURCE_DIR}/LICENSE"
    DESTINATION licenses/brotli
    COMPONENT Dependencies
)
install(
    FILES "${zlib_SOURCE_DIR}/LICENSE"
    DESTINATION licenses/zlib
    COMPONENT Dependencies
)
install(
    FILES "${zstd_SOURCE_DIR}/LICENSE"
    DESTINATION licenses/zstd
    COMPONENT Dependencies
)
