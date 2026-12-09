#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

if(TARGET 3rdParty::PhysX)
    return()
endif()

option(LY_PHYSX_PROFILE_USE_CHECKED_LIBS "Use PhysX checked libraries for profile build configurations" OFF)

block(SCOPE_FOR VARIABLES)
    set(PhysX_DIR "${CMAKE_CURRENT_LIST_DIR}/PhysX/lib/cmake/PhysX")
    find_package(PhysX 5
        CONFIG REQUIRED GLOBAL
        PATHS "${PhysX_DIR}"
        NO_DEFAULT_PATH
        NO_CMAKE_FIND_ROOT_PATH
    )

    if(LY_PHYSX_PROFILE_USE_CHECKED_LIBS)
        set_property(
            TARGET PhysX::physx_lib ${PhysX_LIBRARIES}
            PROPERTY MAP_IMPORTED_CONFIG_PROFILE checked
        )
    endif()
endblock()

add_library(3rdParty::PhysX INTERFACE IMPORTED GLOBAL)
target_link_libraries(3rdParty::PhysX INTERFACE PhysX::physx_lib)

set(PhysX_FOUND TRUE)
