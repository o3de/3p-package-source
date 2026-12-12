#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

block(PROPAGATE OpenEXR_CONFIG OpenEXR_FOUND OpenEXR_VERSION)
    if(COMMAND ly_parse_third_party_dependencies)
        ly_parse_third_party_dependencies(3rdParty::Imath 3rdParty::TBB)
    endif()

    set(OpenEXR_DIR "${CMAKE_CURRENT_LIST_DIR}/OpenEXR/lib/cmake/OpenEXR")
    find_package(OpenEXR CONFIG QUIET GLOBAL NO_DEFAULT_PATH)
endblock()

include(FindPackageHandleStandardArgs)
find_package_handle_standard_args(OpenEXR CONFIG_MODE HANDLE_COMPONENTS HANDLE_VERSION_RANGE)
set(OPENEXR_VERSION "${OpenEXR_VERSION}")
if(NOT OpenEXR_FOUND OR TARGET 3rdParty::OpenEXR)
    return()
endif()

foreach(component IN ITEMS OpenEXR Iex IlmThread OpenEXRCore OpenEXRUtil OpenEXRConfig IexConfig IlmThreadConfig)
    if(TARGET OpenEXR::${component})
        set_target_properties(OpenEXR::${component} PROPERTIES
            MAP_IMPORTED_CONFIG_DEBUG "DEBUG;RELEASE"
            MAP_IMPORTED_CONFIG_MINSIZEREL RELEASE
            MAP_IMPORTED_CONFIG_PROFILE RELEASE
            MAP_IMPORTED_CONFIG_RELWITHDEBINFO RELEASE
        )
        add_library(3rdParty::${component} ALIAS OpenEXR::${component})
    endif()
endforeach()
