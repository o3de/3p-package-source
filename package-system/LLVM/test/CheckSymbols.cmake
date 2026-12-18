#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

cmake_minimum_required(VERSION 3.25)

execute_process(
    COMMAND "${tool}" --build-mode
    OUTPUT_VARIABLE build_mode OUTPUT_STRIP_TRAILING_WHITESPACE COMMAND_ERROR_IS_FATAL ANY
)
if(NOT build_mode STREQUAL "Release")
    message(FATAL_ERROR "The ${config} consumer selected an LLVM tool built in ${build_mode}. Expected Release.")
endif()

if(CMAKE_HOST_WIN32)
    execute_process(
        COMMAND "${readobj}" --coff-imports "${consumer}"
        OUTPUT_VARIABLE imports COMMAND_ERROR_IS_FATAL ANY
    )
    string(TOLOWER "${imports}" imports)
    if(config STREQUAL "Debug")
        if(NOT imports MATCHES "(msvcp140d|vcruntime140d)[.]dll")
            message(FATAL_ERROR "The Debug LLVM consumer did not link the debug MSVC runtime.")
        endif()
    elseif(imports MATCHES "(msvcp140d|vcruntime140d)[.]dll")
        message(FATAL_ERROR "The optimized LLVM consumer linked the debug MSVC runtime.")
    endif()
endif()

cmake_path(GET tool PARENT_PATH bin)
if(CMAKE_HOST_WIN32)
    file(GLOB libraries "${library_dir}/*.dll")
elseif(CMAKE_HOST_APPLE)
    file(GLOB libraries "${bin}/../lib/*.dylib")
else()
    file(GLOB libraries "${bin}/../lib/*.so" "${bin}/../lib/*.so.*")
endif()
if(NOT libraries)
    message(FATAL_ERROR "No shared libraries were installed.")
endif()

foreach(binary IN ITEMS "${tool}" ${libraries})
    if(IS_SYMLINK "${binary}")
        continue()
    endif()
    cmake_path(GET binary FILENAME name)
    execute_process(
        COMMAND "${readobj}" --sections "${binary}"
        OUTPUT_VARIABLE sections COMMAND_ERROR_IS_FATAL ANY
    )
    if(sections MATCHES "Name: ([.]z?debug|__debug_)")
        message(FATAL_ERROR "${name} contains embedded debug sections.")
    endif()
endforeach()
