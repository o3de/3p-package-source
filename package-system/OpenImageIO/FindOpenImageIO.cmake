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
    set(OpenImageIO_FIND_COMPONENTS "")
    find_package(OpenImageIO CONFIG QUIET GLOBAL NO_DEFAULT_PATH)
endblock()

include(FindPackageHandleStandardArgs)
set(OpenImageIO_Tools_FOUND ${OpenImageIO_FOUND})
set(OpenImageIO_Binaries_FOUND ${OpenImageIO_FOUND})
set(OpenImageIO_PythonPlugins_FOUND ${OpenImageIO_FOUND})
find_package_handle_standard_args(OpenImageIO CONFIG_MODE HANDLE_COMPONENTS HANDLE_VERSION_RANGE)
if(NOT OpenImageIO_FOUND OR TARGET 3rdParty::OpenImageIO)
    return()
endif()

set(_tools
    OpenImageIO::iconvert
    OpenImageIO::idiff
    OpenImageIO::igrep
    OpenImageIO::iinfo
    OpenImageIO::maketx
    OpenImageIO::oiiotool
)
set_target_properties(OpenImageIO::OpenImageIO OpenImageIO::PyOpenImageIO ${_tools} PROPERTIES
    MAP_IMPORTED_CONFIG_DEBUG "DEBUG;RELEASE"
    MAP_IMPORTED_CONFIG_MINSIZEREL RELEASE
    MAP_IMPORTED_CONFIG_PROFILE RELEASE
    MAP_IMPORTED_CONFIG_RELWITHDEBINFO RELEASE
)

add_library(3rdParty::OpenImageIO ALIAS OpenImageIO::OpenImageIO)
add_library(3rdParty::OpenImageIO::Tools::Binaries INTERFACE IMPORTED GLOBAL)
add_library(3rdParty::OpenImageIO::Tools::PythonPlugins INTERFACE IMPORTED GLOBAL)

if(COMMAND o3de_enable_exceptions)
    o3de_enable_exceptions(OpenImageIO::OpenImageIO PUBLIC)
endif()

if(COMMAND ly_add_dependencies)
    ly_add_dependencies(OpenImageIO::OpenImageIO
        3rdParty::OpenColorIO
        3rdParty::TBB
    )
    ly_add_dependencies(3rdParty::OpenImageIO::Tools::Binaries ${_tools})
    ly_add_target_files(
        TARGETS 3rdParty::OpenImageIO::Tools::Binaries
        FILES
            "$<TARGET_PROPERTY:OpenImageIO::OpenImageIO,IMPORTED_LOCATION_RELEASE>"
            "$<TARGET_PROPERTY:OpenColorIO::OpenColorIO,IMPORTED_LOCATION_RELEASE>"
            "$<TARGET_PROPERTY:TBB::tbb,IMPORTED_LOCATION_RELEASE>"
    )
    ly_add_dependencies(3rdParty::OpenImageIO::Tools::PythonPlugins OpenImageIO::OpenImageIO)
    set(_python_dir "${CMAKE_CURRENT_LIST_DIR}/OpenImageIO/bin/OpenImageIO")
    ly_add_target_files(
        TARGETS 3rdParty::OpenImageIO::Tools::PythonPlugins
        OUTPUT_SUBDIRECTORY OpenImageIO
        FILES
            "$<TARGET_FILE:OpenImageIO::PyOpenImageIO>"
            "${_python_dir}/__init__.py"
            "${_python_dir}/__init__.pyi"
            "${_python_dir}/py.typed"
    )
    unset(_python_dir)
endif()

unset(_tools)
