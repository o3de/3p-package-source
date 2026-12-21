#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

set(tbb_find_name TBB)
if(CMAKE_FIND_PACKAGE_NAME STREQUAL "oneTBB")
    set(tbb_find_name oneTBB)
endif()

set(TBB_package_dir "${CMAKE_CURRENT_LIST_DIR}/oneTBB")
block(PROPAGATE TBB_CONFIG TBB_FOUND TBB_VERSION)
    set(version_args ${${tbb_find_name}_FIND_VERSION_COMPLETE})
    if(${tbb_find_name}_FIND_VERSION_EXACT)
        list(APPEND version_args EXACT)
    endif()

    set(TBB_DIR "${TBB_package_dir}/lib/cmake/TBB")
    find_package(TBB ${version_args} CONFIG QUIET GLOBAL NO_DEFAULT_PATH)
endblock()

set(${tbb_find_name}_CONFIG "${TBB_CONFIG}")
set(${tbb_find_name}_VERSION "${TBB_VERSION}")
include(FindPackageHandleStandardArgs)
find_package_handle_standard_args(${tbb_find_name} CONFIG_MODE HANDLE_VERSION_RANGE)
if(NOT ${tbb_find_name}_FOUND)
    return()
endif()

set_target_properties(TBB::tbb PROPERTIES
    MAP_IMPORTED_CONFIG_DEBUG "DEBUG;RELEASE"
    MAP_IMPORTED_CONFIG_MINSIZEREL RELEASE
    MAP_IMPORTED_CONFIG_PROFILE RELEASE
    MAP_IMPORTED_CONFIG_RELWITHDEBINFO RELEASE
)

if(COMMAND o3de_enable_exceptions)
    o3de_enable_exceptions(TBB::tbb PUBLIC)
endif()

if(NOT TARGET 3rdParty::TBB)
    add_library(3rdParty::TBB ALIAS TBB::tbb)
endif()
if(NOT TARGET 3rdParty::oneTBB)
    add_library(3rdParty::oneTBB ALIAS TBB::tbb)
endif()
