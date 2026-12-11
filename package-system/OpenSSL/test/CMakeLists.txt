#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

cmake_minimum_required(VERSION 3.20)
project(OpenSSLTests LANGUAGES C)

list(PREPEND CMAKE_MODULE_PATH "${OPENSSL_PACKAGE_ROOT}")
find_package(OpenSSL ${EXPECTED_OPENSSL_VERSION} EXACT REQUIRED MODULE)

string(REPLACE "." ";" version_components "${EXPECTED_OPENSSL_VERSION}")
list(GET version_components 0 expected_major)
list(GET version_components 1 expected_minor)
list(GET version_components 2 expected_patch)
add_compile_definitions(
    EXPECTED_MAJOR=${expected_major}
    EXPECTED_MINOR=${expected_minor}
    EXPECTED_PATCH=${expected_patch}
)

add_executable(OpenSSLTest main.c)
target_link_libraries(OpenSSLTest PRIVATE OpenSSL::SSL)
file(GENERATE
    OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/smoke-executable.txt"
    CONTENT "$<TARGET_FILE:OpenSSLTest>"
)

if (OPENSSL_TEST_SHARED)
    add_library(openssl_shared_smoke SHARED main.c)
    target_link_libraries(openssl_shared_smoke PRIVATE OpenSSL::SSL)
    target_link_options(openssl_shared_smoke PRIVATE -Wl,--no-undefined)
endif()

if (NOT CMAKE_CROSSCOMPILING OR EMSCRIPTEN)
    enable_testing()
    add_test(NAME package_smoke COMMAND OpenSSLTest)
endif()
