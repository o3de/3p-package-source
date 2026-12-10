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

get_target_property(library TBB::tbb IMPORTED_LOCATION_RELEASE)
cmake_path(IS_PREFIX TBB_package_dir "${library}" NORMALIZE bundled_library)
if(NOT bundled_library)
    message(FATAL_ERROR "TBB::tbb points to ${library}, outside ${TBB_package_dir}.")
endif()

set_target_properties(TBB::tbb PROPERTIES
    MAP_IMPORTED_CONFIG_PROFILE RELEASE
    MAP_IMPORTED_CONFIG_RELWITHDEBINFO RELEASE
    MAP_IMPORTED_CONFIG_MINSIZEREL RELEASE
)
get_target_property(configurations TBB::tbb IMPORTED_CONFIGURATIONS)
if(NOT "DEBUG" IN_LIST configurations)
    set_property(TARGET TBB::tbb PROPERTY MAP_IMPORTED_CONFIG_DEBUG RELEASE)
endif()

foreach(alias IN ITEMS 3rdParty::TBB 3rdParty::oneTBB)
    if(TARGET ${alias})
        get_target_property(aliased_target ${alias} ALIASED_TARGET)
        if(NOT aliased_target STREQUAL "TBB::tbb")
            message(FATAL_ERROR "${alias} already names another target.")
        endif()
    else()
        add_library(${alias} ALIAS TBB::tbb)
    endif()
endforeach()
