#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

set(DirectXShaderCompiler_FOUND TRUE)
if(TARGET 3rdParty::DirectXShaderCompiler)
    return()
endif()

block()
    set(root "${CMAKE_CURRENT_LIST_DIR}/DirectXShaderCompiler")

    add_library(3rdParty::DirectXShaderCompiler INTERFACE IMPORTED GLOBAL)
    add_library(3rdParty::DxcHost INTERFACE IMPORTED GLOBAL)
    add_library(3rdParty::Dxcompiler SHARED IMPORTED GLOBAL)
    set(include "${root}/include")
    if(CMAKE_HOST_WIN32)
        set(postfix "$<$<CONFIG:Debug>:_d>")
        set(bin "${root}/bin/$<IF:$<CONFIG:Debug>,Debug,Release>")
        set(runtime "${bin}/dxc.exe" "${bin}/dxcompiler.dll" "${bin}/dxil.dll")
        set(spirv "${root}/lib/SPIRV-Tools${postfix}.lib")
        set_target_properties(3rdParty::Dxcompiler PROPERTIES
            IMPORTED_CONFIGURATIONS "RELEASE;DEBUG"
            MAP_IMPORTED_CONFIG_PROFILE RELEASE
            IMPORTED_LOCATION_DEBUG "${root}/bin/Debug/dxcompiler.dll"
            IMPORTED_IMPLIB_DEBUG "${root}/lib/dxcompiler_d.lib"
            IMPORTED_LOCATION_RELEASE "${root}/bin/Release/dxcompiler.dll"
            IMPORTED_IMPLIB_RELEASE "${root}/lib/dxcompiler.lib"
        )
        add_library(3rdParty::DxilHash INTERFACE IMPORTED GLOBAL)
        target_include_directories(3rdParty::DxilHash SYSTEM INTERFACE ${include})
        target_link_libraries(3rdParty::DxilHash INTERFACE "${root}/lib/LLVMDxilHash${postfix}.lib")

        add_library(3rdParty::DxilBuilder INTERFACE IMPORTED GLOBAL)
        target_link_libraries(3rdParty::DxilBuilder INTERFACE 3rdParty::DxilHash version ole32 oleaut32 uuid advapi32 shell32)
        foreach(library LLVMBitReader LLVMBitWriter LLVMCore LLVMDXIL LLVMDxcSupport LLVMDxilContainer LLVMDxilRootSignature LLVMMSSupport LLVMSupport)
            target_link_libraries(3rdParty::DxilBuilder INTERFACE "${root}/lib/${library}${postfix}.lib")
        endforeach()
    else()
        set(compiler "${root}/lib/libdxcompiler${CMAKE_SHARED_LIBRARY_SUFFIX}")
        set(runtime "${root}/bin/dxc" "${compiler}" "${root}/lib/libdxil${CMAKE_SHARED_LIBRARY_SUFFIX}")
        set(spirv "${root}/lib/libSPIRV-Tools.a")
        set_target_properties(3rdParty::Dxcompiler PROPERTIES IMPORTED_LOCATION "${compiler}")
    endif()

    target_include_directories(3rdParty::Dxcompiler SYSTEM INTERFACE ${include})
    target_include_directories(3rdParty::DxcHost SYSTEM INTERFACE ${include})
    target_link_libraries(3rdParty::DxcHost INTERFACE "${spirv}" ${CMAKE_DL_LIBS})
    if(COMMAND ly_add_target_files)
        ly_add_target_files(TARGETS 3rdParty::DirectXShaderCompiler OUTPUT_SUBDIRECTORY Builders/DXC FILES ${runtime})
    endif()
endblock()
