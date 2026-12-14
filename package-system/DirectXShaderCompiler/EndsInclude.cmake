#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

# DXC_CMAKE_ENDS_INCLUDE runs after DXC has defined its targets.
# Keep the upstream build intact and install just the tools and libraries Atom uses.
get_directory_property(subdirectories SUBDIRECTORIES)
foreach(directory IN LISTS subdirectories)
    set_property(DIRECTORY "${directory}" PROPERTY EXCLUDE_FROM_ALL TRUE)
endforeach()

# DXC inherits Clang's executable version. Build dxc directly without a versioned symlink.
set_property(TARGET dxc PROPERTY VERSION)

# Pair DXC and LLVM source headers with the headers generated for this host.
install(
    DIRECTORY
        include/dxc
        include/llvm
        include/llvm-c
        "${CMAKE_BINARY_DIR}/include/"
        external/SPIRV-Tools/include/spirv-tools
        external/SPIRV-Headers/include/spirv
    DESTINATION include
    COMPONENT Headers
    FILES_MATCHING
    PATTERN "*.h"
    PATTERN "*.hpp"
    PATTERN "*.inc"
    PATTERN "*.def"
    PATTERN "*.gen"
    PATTERN "*.inl"
    PATTERN "CMakeFiles" EXCLUDE
    PATTERN "Test" EXCLUDE
    PATTERN "tmp" EXCLUDE
    PATTERN "tmpdxcetw.h" EXCLUDE
)
foreach(project SPIRV-Tools SPIRV-Headers)
    install(
        FILES "external/${project}/LICENSE"
        DESTINATION .
        RENAME "${project}-LICENSE"
    )
endforeach()

if(WIN32)
    set(bin "bin/${CMAKE_BUILD_TYPE}")
    set(postfix "")
    if(CMAKE_BUILD_TYPE STREQUAL "Debug")
        set(postfix "_d")
    else()
        # Embedded debug information keeps the static libraries self-contained.
        # DXC omits its usual Release linker flags when this format is selected.
        foreach(target dxc dxcompiler dxildll)
            target_link_options(${target} PRIVATE /DEBUG:FULL /OPT:REF /OPT:ICF)
        endforeach()
    endif()
    install(
        FILES
            "$<TARGET_FILE:dxc>"
            "$<TARGET_FILE:dxcompiler>"
            "$<TARGET_FILE:dxildll>"
            "$<TARGET_PDB_FILE:dxc>"
            "$<TARGET_PDB_FILE:dxcompiler>"
            "$<TARGET_PDB_FILE:dxildll>"
        DESTINATION "${bin}"
    )
    install(
        FILES "$<TARGET_LINKER_FILE:dxcompiler>"
        DESTINATION lib
        RENAME "dxcompiler${postfix}.lib"
    )
    install(
        FILES "$<TARGET_FILE:SPIRV-Tools-static>"
        DESTINATION lib
        RENAME "SPIRV-Tools${postfix}.lib"
    )

    foreach(library LLVMBitReader LLVMBitWriter LLVMCore LLVMDXIL LLVMDxcSupport LLVMDxilContainer LLVMDxilHash LLVMDxilRootSignature LLVMMSSupport LLVMSupport)
        install(FILES "$<TARGET_FILE:${library}>" DESTINATION lib RENAME "${library}${postfix}.lib")
    endforeach()
else()
    install(
        FILES "$<TARGET_FILE:SPIRV-Tools-static>"
        DESTINATION lib
    )

    # DXC uses the target name (dxildll) for the Unix library ID but writes libdxil.
    get_target_property(dxil_link_flags dxildll LINK_FLAGS)
    string(REPLACE "libdxildll${CMAKE_SHARED_LIBRARY_SUFFIX}" "libdxil${CMAKE_SHARED_LIBRARY_SUFFIX}"
        dxil_link_flags "${dxil_link_flags}")
    set_property(TARGET dxildll PROPERTY LINK_FLAGS "${dxil_link_flags}")

    # Support both the package layout and the engine's flat Builders directory.
    if(APPLE)
        set_target_properties(dxcompiler dxildll PROPERTIES
            BUILD_WITH_INSTALL_NAME_DIR TRUE
            INSTALL_NAME_DIR "@rpath"
        )
        set(rpath "@loader_path/../lib;@loader_path")
    else()
        set(rpath "$ORIGIN/../lib;$ORIGIN")
    endif()
    set_target_properties(dxc PROPERTIES
        BUILD_WITH_INSTALL_RPATH TRUE
        INSTALL_RPATH "${rpath}"
    )

    # Extract symbols from unstripped build outputs even when reinstalling over an existing package.
    cmake_policy(SET CMP0087 NEW)
    install(CODE [[
        function(install_dxc_binary source path)
            set(binary "${CMAKE_INSTALL_PREFIX}/${path}")
            get_filename_component(directory "${binary}" DIRECTORY)
            file(MAKE_DIRECTORY "${directory}")
            if(CMAKE_HOST_APPLE)
                execute_process(COMMAND dsymutil "${source}" -o "${binary}.dSYM" COMMAND_ERROR_IS_FATAL ANY)
                execute_process(COMMAND strip -S -o "${binary}" "${source}" COMMAND_ERROR_IS_FATAL ANY)
                execute_process(COMMAND codesign --force --sign - "${binary}" COMMAND_ERROR_IS_FATAL ANY)
            else()
                execute_process(COMMAND objcopy --only-keep-debug "${source}" "${binary}.debug" COMMAND_ERROR_IS_FATAL ANY)
                execute_process(COMMAND objcopy --strip-debug "--add-gnu-debuglink=${binary}.debug"
                    "${source}" "${binary}" COMMAND_ERROR_IS_FATAL ANY)
            endif()
        endfunction()
    ]])
    install(CODE [[
        install_dxc_binary("$<TARGET_FILE:dxc>" bin/$<TARGET_FILE_NAME:dxc>)
        install_dxc_binary("$<TARGET_FILE:dxcompiler>" lib/$<TARGET_FILE_NAME:dxcompiler>)
        install_dxc_binary("$<TARGET_FILE:dxildll>" lib/$<TARGET_FILE_NAME:dxildll>)
    ]])
endif()
