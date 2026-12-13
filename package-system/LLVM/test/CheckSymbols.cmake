#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

cmake_minimum_required(VERSION 3.25)

set(expected_mode Release)
if(CMAKE_HOST_WIN32 AND config STREQUAL "Debug")
    set(expected_mode Debug)
endif()
execute_process(
    COMMAND "${tool}" --build-mode
    OUTPUT_VARIABLE build_mode OUTPUT_STRIP_TRAILING_WHITESPACE COMMAND_ERROR_IS_FATAL ANY
)
if(NOT build_mode STREQUAL expected_mode)
    message(FATAL_ERROR "The ${config} consumer selected an LLVM binary built in ${build_mode}. Expected ${expected_mode}.")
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
    file(GLOB libraries "${bin}/*.dll")
elseif(CMAKE_HOST_APPLE)
    file(GLOB libraries "${bin}/../lib/*.dylib")
else()
    file(GLOB libraries "${bin}/../lib/*.so" "${bin}/../lib/*.so.*")
    list(FILTER libraries EXCLUDE REGEX "[.]debug$")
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

    if(CMAKE_HOST_WIN32)
        cmake_path(GET binary STEM LAST_ONLY stem)
        execute_process(
            COMMAND "${readobj}" --coff-debug-directory "${binary}"
            OUTPUT_VARIABLE directory COMMAND_ERROR_IS_FATAL ANY
        )
        execute_process(
            COMMAND "${bin}/llvm-pdbutil.exe" dump -summary "${bin}/${stem}.pdb"
            OUTPUT_VARIABLE summary COMMAND_ERROR_IS_FATAL ANY
        )
        string(REGEX MATCH "GUID: [{][0-9A-Fa-f-]+[}]" guid "${directory}")
        string(REGEX MATCH "Age: [0-9]+" age "${directory}")
        if(NOT guid OR NOT age OR NOT summary MATCHES "${guid}" OR NOT summary MATCHES "${age}"
            OR NOT summary MATCHES "Has Debug Info: true")
            message(FATAL_ERROR "${name} has no matching PDB with debug information.")
        endif()
        continue()
    endif()

    if(CMAKE_HOST_APPLE)
        set(symbols "${bin}/../symbols/${name}.dSYM/Contents/Resources/DWARF/${name}")
        execute_process(
            COMMAND xcrun dwarfdump --uuid "${binary}"
            OUTPUT_VARIABLE binary_uuid COMMAND_ERROR_IS_FATAL ANY
        )
        execute_process(
            COMMAND xcrun dwarfdump --uuid "${symbols}"
            OUTPUT_VARIABLE symbol_uuid COMMAND_ERROR_IS_FATAL ANY
        )
        string(REGEX MATCH "UUID: [A-Za-z0-9-]+" uuid "${binary_uuid}")
        if(NOT uuid OR NOT symbol_uuid MATCHES "${uuid}")
            message(FATAL_ERROR "The dSYM does not match ${name}.")
        endif()
    elseif(CMAKE_HOST_UNIX)
        set(symbols "${binary}.debug")
        execute_process(
            COMMAND "${readobj}" --string-dump=.gnu_debuglink "${binary}"
            OUTPUT_VARIABLE debuglink COMMAND_ERROR_IS_FATAL ANY
        )
        string(FIND "${debuglink}" "${name}.debug" offset)
        if(offset EQUAL -1)
            message(FATAL_ERROR "Missing or incorrect .gnu_debuglink in ${name}.")
        endif()
    endif()

    execute_process(
        COMMAND "${readobj}" --sections "${symbols}"
        OUTPUT_VARIABLE debug_sections COMMAND_ERROR_IS_FATAL ANY
    )
    if(NOT debug_sections MATCHES "Name: ([.]|__)debug_info")
        message(FATAL_ERROR "${symbols} is missing DWARF debug information.")
    endif()
endforeach()
