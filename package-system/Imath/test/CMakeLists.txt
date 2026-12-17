#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

cmake_minimum_required(VERSION 3.25)
project(ImathTest LANGUAGES CXX)

if(IMATH_FIND_MODE STREQUAL "CONFIG")
    find_package(Imath 3.1 CONFIG REQUIRED PATHS "$ENV{TARGET_INSTALL_ROOT}" NO_DEFAULT_PATH)
elseif(IMATH_FIND_MODE STREQUAL "MODULE")
    list(PREPEND CMAKE_MODULE_PATH "$ENV{PACKAGE_ROOT}")
    find_package(Imath 3.1 MODULE REQUIRED)
    if(NOT TARGET 3rdParty::Imath OR NOT TARGET 3rdParty::ImathConfig)
        message(FATAL_ERROR "Imath module is missing its targets")
    endif()
else()
    message(FATAL_ERROR "Set IMATH_FIND_MODE to CONFIG or MODULE")
endif()

# OpenImageIO uses this path to collect the packaged Imath license notice.
if(NOT Imath_DIR OR NOT EXISTS "${Imath_DIR}/../../../LICENSE.md")
    message(FATAL_ERROR "Cannot find the packaged Imath license relative to Imath_DIR='${Imath_DIR}'")
endif()

enable_testing()
add_executable(ImathTest main.cpp)
target_link_libraries(ImathTest PRIVATE Imath::Imath)
add_test(NAME ImathTest COMMAND ImathTest)
