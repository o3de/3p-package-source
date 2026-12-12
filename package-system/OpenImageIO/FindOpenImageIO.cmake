#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

block(PROPAGATE OpenImageIO_CONFIG OpenImageIO_FOUND OpenImageIO_VERSION)
    if(COMMAND ly_parse_third_party_dependencies)
        ly_parse_third_party_dependencies(3rdParty::Imath 3rdParty::OpenColorIO 3rdParty::TBB)
    endif()

    set(OpenImageIO_DIR "${CMAKE_CURRENT_LIST_DIR}/OpenImageIO/lib/cmake/OpenImageIO")
    find_package(OpenImageIO CONFIG QUIET GLOBAL NO_DEFAULT_PATH)
endblock()

include(FindPackageHandleStandardArgs)
find_package_handle_standard_args(OpenImageIO CONFIG_MODE HANDLE_COMPONENTS HANDLE_VERSION_RANGE)
if(NOT OpenImageIO_FOUND OR TARGET 3rdParty::OpenImageIO)
    return()
endif()

set_target_properties(OpenImageIO::OpenImageIO PROPERTIES
    MAP_IMPORTED_CONFIG_DEBUG "DEBUG;RELEASE"
    MAP_IMPORTED_CONFIG_MINSIZEREL RELEASE
    MAP_IMPORTED_CONFIG_PROFILE RELEASE
    MAP_IMPORTED_CONFIG_RELWITHDEBINFO RELEASE
)

add_library(3rdParty::OpenImageIO ALIAS OpenImageIO::OpenImageIO)

if(COMMAND ly_add_dependencies)
    ly_add_dependencies(OpenImageIO::OpenImageIO
        3rdParty::OpenColorIO
        3rdParty::TBB
    )
endif()
