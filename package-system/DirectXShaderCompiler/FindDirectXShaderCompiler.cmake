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
    add_library(3rdParty::DirectXShaderCompiler::Host INTERFACE IMPORTED GLOBAL)
    set(include "${root}/include")
    if(CMAKE_HOST_WIN32)
        set(bin "${root}/bin/$<IF:$<CONFIG:Debug>,Debug,Release>")
        set(runtime "${bin}/dxc.exe" "${bin}/dxcompiler.dll" "${bin}/dxil.dll")
        add_library(3rdParty::DirectXShaderCompiler::DxilHash INTERFACE IMPORTED GLOBAL)
        target_include_directories(3rdParty::DirectXShaderCompiler::DxilHash SYSTEM INTERFACE ${include})
        target_link_libraries(3rdParty::DirectXShaderCompiler::DxilHash INTERFACE "${root}/lib/LLVMDxilHash$<$<CONFIG:Debug>:_d>.lib")

        add_library(3rdParty::DirectXShaderCompiler::DxilBuilder INTERFACE IMPORTED GLOBAL)
        target_link_libraries(3rdParty::DirectXShaderCompiler::DxilBuilder INTERFACE 3rdParty::DirectXShaderCompiler::DxilHash version ole32 oleaut32 uuid advapi32 shell32)
        foreach(library LLVMBitReader LLVMBitWriter LLVMCore LLVMDXIL LLVMDxcSupport LLVMDxilContainer LLVMDxilRootSignature LLVMMSSupport LLVMSupport)
            target_link_libraries(3rdParty::DirectXShaderCompiler::DxilBuilder INTERFACE "${root}/lib/${library}$<$<CONFIG:Debug>:_d>.lib")
        endforeach()
    else()
        set(compiler "${root}/lib/libdxcompiler${CMAKE_SHARED_LIBRARY_SUFFIX}")
        set(runtime "${root}/bin/dxc" "${compiler}" "${root}/lib/libdxil${CMAKE_SHARED_LIBRARY_SUFFIX}")
    endif()

    target_include_directories(3rdParty::DirectXShaderCompiler::Host SYSTEM INTERFACE ${include})
    target_link_libraries(3rdParty::DirectXShaderCompiler::Host INTERFACE ${CMAKE_DL_LIBS})
    if(COMMAND ly_add_target_files)
        ly_add_target_files(TARGETS 3rdParty::DirectXShaderCompiler OUTPUT_SUBDIRECTORY Builders/DXC FILES ${runtime})
    endif()
endblock()
