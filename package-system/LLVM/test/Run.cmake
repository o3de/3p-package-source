#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

cmake_minimum_required(VERSION 3.25)

if("$ENV{PACKAGE_ROOT}" STREQUAL "" OR "$ENV{TEMP_FOLDER}" STREQUAL "")
    message(FATAL_ERROR "Set PACKAGE_ROOT to the LLVM package image and TEMP_FOLDER to the test workspace.")
endif()

set(build_dir "$ENV{TEMP_FOLDER}/package-test")
set(configs Debug Profile Release)

execute_process(
    COMMAND "${CMAKE_COMMAND}"
    -S "${CMAKE_CURRENT_LIST_DIR}"
    -B "${build_dir}"
    -G "Ninja Multi-Config"
    "-DCMAKE_CONFIGURATION_TYPES=${configs}"
    "-DLLVM_PACKAGE_ROOT:PATH=$ENV{PACKAGE_ROOT}"
    COMMAND_ERROR_IS_FATAL ANY
)

foreach(config IN LISTS configs)
    execute_process(
        COMMAND "${CMAKE_COMMAND}" --build "${build_dir}" --config "${config}" --parallel 2
        COMMAND_ERROR_IS_FATAL ANY
    )
    execute_process(
        COMMAND "${CMAKE_CTEST_COMMAND}" --test-dir "${build_dir}" -C "${config}" --output-on-failure
        COMMAND_ERROR_IS_FATAL ANY
    )
endforeach()
