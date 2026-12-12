#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

cmake_minimum_required(VERSION 3.25)
project(test_openexr LANGUAGES CXX)

find_package(OpenEXR REQUIRED MODULE)

add_executable(test_openexr main.cpp)
target_link_libraries(test_openexr PRIVATE 3rdParty::OpenEXR)

if(WIN32)
    add_custom_command(TARGET test_openexr POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "$<TARGET_FILE:TBB::tbb>" "$<TARGET_FILE_DIR:test_openexr>"
        VERBATIM
    )
endif()

enable_testing()
add_test(NAME OpenEXR COMMAND test_openexr
    "${CMAKE_CURRENT_SOURCE_DIR}/base_Log2-48nits_16_LUT.exr"
    "${CMAKE_CURRENT_SOURCE_DIR}/atom_brdf.exr"
)
