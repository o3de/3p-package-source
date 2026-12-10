#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

set(OpenColorIO_package_dir "${CMAKE_CURRENT_LIST_DIR}/OpenColorIO")
set(OpenColorIO_config_dir "${OpenColorIO_package_dir}/lib/cmake/OpenColorIO")

block(PROPAGATE OpenColorIO_VERSION OpenColorIO_FOUND OPENCOLORIO_FOUND)
    set(PACKAGE_VERSION "")
    set(PACKAGE_VERSION_UNSUITABLE FALSE)
    include("${OpenColorIO_config_dir}/OpenColorIOConfigVersion.cmake" OPTIONAL)

    set(OpenColorIO_VERSION "")
    if(PACKAGE_VERSION AND NOT PACKAGE_VERSION_UNSUITABLE
        AND EXISTS "${OpenColorIO_config_dir}/OpenColorIOConfig.cmake")
        set(OpenColorIO_VERSION "${PACKAGE_VERSION}")
    endif()

    include(FindPackageHandleStandardArgs)
    find_package_handle_standard_args(OpenColorIO
        REQUIRED_VARS OpenColorIO_VERSION
        VERSION_VAR OpenColorIO_VERSION
        HANDLE_COMPONENTS HANDLE_VERSION_RANGE
    )
endblock()

if(NOT OpenColorIO_FOUND OR TARGET 3rdParty::OpenColorIO)
    return()
endif()

block()
    set(OpenColorIO_DIR "${OpenColorIO_config_dir}")
    find_package(OpenColorIO "${OpenColorIO_VERSION}"
        EXACT CONFIG REQUIRED QUIET GLOBAL NO_DEFAULT_PATH
    )

    get_target_property(library OpenColorIO::OpenColorIO IMPORTED_LOCATION_RELEASE)
    cmake_path(IS_PREFIX OpenColorIO_package_dir "${library}" NORMALIZE bundled_library)
    if(NOT bundled_library)
        message(FATAL_ERROR "OpenColorIO::OpenColorIO already refers to a different package: ${library}")
    endif()

    get_target_property(imported_global OpenColorIO::OpenColorIO IMPORTED_GLOBAL)
    if(NOT imported_global)
        get_target_property(import_directory OpenColorIO::OpenColorIO SOURCE_DIR)
        if(NOT import_directory STREQUAL CMAKE_CURRENT_SOURCE_DIR)
            message(FATAL_ERROR
                "OpenColorIO::OpenColorIO was imported locally in ${import_directory}. "
                "Use find_package(OpenColorIO CONFIG GLOBAL) there before loading the package."
            )
        endif()
        set_property(TARGET OpenColorIO::OpenColorIO PROPERTY IMPORTED_GLOBAL TRUE)
    endif()
endblock()

get_target_property(configurations OpenColorIO::OpenColorIO IMPORTED_CONFIGURATIONS)
set_target_properties(OpenColorIO::OpenColorIO PROPERTIES
    MAP_IMPORTED_CONFIG_PROFILE RELEASE
    MAP_IMPORTED_CONFIG_RELWITHDEBINFO RELEASE
    MAP_IMPORTED_CONFIG_MINSIZEREL RELEASE
)
if(NOT "DEBUG" IN_LIST configurations)
    set_property(
        TARGET OpenColorIO::OpenColorIO
        PROPERTY MAP_IMPORTED_CONFIG_DEBUG RELEASE
    )
endif()

add_library(3rdParty::OpenColorIO ALIAS OpenColorIO::OpenColorIO)
