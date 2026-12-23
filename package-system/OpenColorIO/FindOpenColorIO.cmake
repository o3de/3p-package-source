#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

block(PROPAGATE OpenColorIO_VERSION OpenColorIO_FOUND OPENCOLORIO_FOUND)
    set(_config_dir "${CMAKE_CURRENT_LIST_DIR}/OpenColorIO/lib/cmake/OpenColorIO")
    set(PACKAGE_VERSION "")
    set(PACKAGE_VERSION_UNSUITABLE FALSE)
    include("${_config_dir}/OpenColorIOConfigVersion.cmake" OPTIONAL)

    set(OpenColorIO_VERSION "")
    if(PACKAGE_VERSION AND NOT PACKAGE_VERSION_UNSUITABLE
        AND EXISTS "${_config_dir}/OpenColorIOConfig.cmake")
        set(OpenColorIO_VERSION "${PACKAGE_VERSION}")
    endif()

    include(FindPackageHandleStandardArgs)
    find_package_handle_standard_args(OpenColorIO
        REQUIRED_VARS OpenColorIO_VERSION
        VERSION_VAR OpenColorIO_VERSION
        HANDLE_COMPONENTS HANDLE_VERSION_RANGE
    )

    if(OpenColorIO_FOUND AND NOT TARGET 3rdParty::OpenColorIO)
        set(OpenColorIO_DIR "${_config_dir}")
        find_package(OpenColorIO "${OpenColorIO_VERSION}"
            EXACT CONFIG REQUIRED QUIET GLOBAL NO_DEFAULT_PATH
        )
    endif()
endblock()

if(NOT OpenColorIO_FOUND OR TARGET 3rdParty::OpenColorIO)
    return()
endif()

set_target_properties(OpenColorIO::OpenColorIO PROPERTIES
    MAP_IMPORTED_CONFIG_PROFILE RELEASE
    MAP_IMPORTED_CONFIG_RELWITHDEBINFO RELEASE
    MAP_IMPORTED_CONFIG_MINSIZEREL RELEASE
    MAP_IMPORTED_CONFIG_DEBUG "DEBUG;RELEASE"
)

add_library(3rdParty::OpenColorIO ALIAS OpenColorIO::OpenColorIO)

if(COMMAND o3de_enable_exceptions)
    o3de_enable_exceptions(OpenColorIO::OpenColorIO PUBLIC)
endif()
