#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

if(TARGET 3rdParty::ispc-texture-compressor)
    set(ispc-texture-compressor_FOUND TRUE)
    return()
endif()

find_package(ispc-texture-compressor CONFIG REQUIRED GLOBAL
    PATHS "${CMAKE_CURRENT_LIST_DIR}/ispc-texture-compressor"
    NO_DEFAULT_PATH
)

add_library(3rdParty::ispc-texture-compressor ALIAS ispc-texture-compressor::ispc-texture-compressor)
add_library(3rdParty::ISPCTexComp ALIAS ispc-texture-compressor::ispc-texture-compressor)
