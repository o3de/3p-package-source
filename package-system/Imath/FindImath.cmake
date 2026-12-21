#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

block(PROPAGATE Imath_CONFIG Imath_DIR Imath_FOUND Imath_VERSION)
    set(Imath_DIR "${CMAKE_CURRENT_LIST_DIR}/Imath/lib/cmake/Imath")
    find_package(Imath CONFIG QUIET GLOBAL NO_DEFAULT_PATH)
endblock()

include(FindPackageHandleStandardArgs)
find_package_handle_standard_args(Imath CONFIG_MODE HANDLE_COMPONENTS HANDLE_VERSION_RANGE)
if(NOT Imath_FOUND OR TARGET 3rdParty::Imath)
    return()
endif()

set_target_properties(Imath::Imath PROPERTIES
    MAP_IMPORTED_CONFIG_DEBUG "DEBUG;RELEASE"
    MAP_IMPORTED_CONFIG_MINSIZEREL RELEASE
    MAP_IMPORTED_CONFIG_PROFILE RELEASE
    MAP_IMPORTED_CONFIG_RELWITHDEBINFO RELEASE
)

add_library(3rdParty::Imath ALIAS Imath::Imath)
add_library(3rdParty::ImathConfig ALIAS Imath::ImathConfig)

if(COMMAND o3de_enable_exceptions)
    o3de_enable_exceptions(Imath::Imath PUBLIC)
    o3de_enable_exceptions(Imath::ImathConfig PUBLIC)
endif()
