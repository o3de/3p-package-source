#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

cmake_minimum_required(VERSION 3.25)

set(configurations Release)
if(TEST_DEBUG)
    list(APPEND configurations Debug)
endif()

foreach(mode IN ITEMS CONFIG MODULE)
    foreach(config IN LISTS configurations)
        set(build_dir "$ENV{TEMP_FOLDER}/test-imath-${mode}-${config}")
        execute_process(
            COMMAND "${CMAKE_COMMAND}" --fresh -S "${CMAKE_CURRENT_LIST_DIR}" -B "${build_dir}" -G Ninja
                "-DCMAKE_BUILD_TYPE=${config}" "-DIMATH_FIND_MODE=${mode}"
            COMMAND_ERROR_IS_FATAL ANY
        )
        execute_process(COMMAND "${CMAKE_COMMAND}" --build "${build_dir}" COMMAND_ERROR_IS_FATAL ANY)
        execute_process(
            COMMAND "${CMAKE_CTEST_COMMAND}" --test-dir "${build_dir}" --output-on-failure
            COMMAND_ERROR_IS_FATAL ANY
        )
    endforeach()
endforeach()
