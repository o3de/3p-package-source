#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#

cmake_minimum_required(VERSION 3.26)

include(FetchContent)
find_package(Git REQUIRED)
find_package(Threads REQUIRED)
set(CMAKE_POLICY_DEFAULT_CMP0077 NEW)
set(CMAKE_POLICY_DEFAULT_CMP0126 NEW)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(BUILD_SHARED_LIBS OFF)

set(ZLIB_BUILD_SHARED OFF)
set(ZLIB_BUILD_TESTING OFF)
set(ZLIB_INSTALL OFF)
FetchContent_Declare(zlib
    URL https://github.com/madler/zlib/releases/download/v1.4/zlib-1.4.tar.gz
    URL_HASH SHA256=02dd159783677a749c04adbdd02b55b8a2bcc7e054f51b76b549199a916ad584
    OVERRIDE_FIND_PACKAGE
)

set(ZSTD_BUILD_SHARED OFF)
set(ZSTD_BUILD_PROGRAMS OFF)
set(ZSTD_BUILD_TESTS OFF)
set(ZSTD_MULTITHREAD_SUPPORT ON)
FetchContent_Declare(zstd
    URL https://github.com/meta/zstd/releases/download/v1.6.0/zstd-1.6.0.tar.gz
    URL_HASH SHA256=2ba599ae2a257976278e7e71e998433a387bfd18aa7b78678229fd5d84f5e9b8
    SOURCE_SUBDIR build/cmake
    OVERRIDE_FIND_PACKAGE
)

set(LIBXML2_WITH_ICONV OFF)
set(LIBXML2_WITH_MODULES OFF)
set(LIBXML2_WITH_PROGRAMS OFF)
set(LIBXML2_WITH_TESTS OFF)
FetchContent_Declare(LibXml2
    URL https://download.gnome.org/sources/libxml2/2.15/libxml2-2.15.4.tar.xz
    URL_HASH SHA256=98087fd181d9070724f3fbc65c7377db03038eb92bd882374daff44940138821
    OVERRIDE_FIND_PACKAGE
)

set(Z3_INCLUDE_GIT_HASH OFF)
set(Z3_INCLUDE_GIT_DESCRIBE OFF)
FetchContent_Declare(Z3
    URL https://github.com/Z3Prover/z3/releases/download/z3-5.5.0/z3-5.5.0-source.tar.gz
    URL_HASH SHA256=ae601820dab340a831df42f7d2f74ff13a523a2616dcec98002b0fb66db2c83d
    PATCH_COMMAND "${GIT_EXECUTABLE}" apply --no-index --ignore-whitespace "${CMAKE_CURRENT_SOURCE_DIR}/z3-diagnostics.patch"
    OVERRIDE_FIND_PACKAGE
)

FetchContent_MakeAvailable(zlib zstd LibXml2 Z3)

if(LLVM_LINK_LLVM_DYLIB)
    # Keep Z3's C API private so unused solver code can be discarded by the linker.
    target_compile_definitions(z3_internal_options INTERFACE Z3_API=)
    if(NOT APPLE)
        target_compile_options(z3_internal_options INTERFACE -ffunction-sections -fdata-sections)
    endif()
endif()

# zstd already exports its static library in a separate export set.
# Reuse its objects so LLVM and LLD can both refer to a single SDK target.
add_library(LLVMZstd STATIC $<TARGET_OBJECTS:libzstd_static>)
target_include_directories(LLVMZstd INTERFACE "$<BUILD_INTERFACE:${zstd_SOURCE_DIR}/lib>")
target_link_libraries(LLVMZstd PRIVATE Threads::Threads)
add_library(ZLIB::ZLIB ALIAS zlibstatic)
add_library(zstd::libzstd_static ALIAS LLVMZstd)
add_library(LLVMZlib ALIAS zlibstatic)
add_library(LLVMXml2 ALIAS LibXml2)
add_library(LLVMZ3 ALIAS libz3)

# LLVM's configure-time link probes require prebuilt files.
# These are targets in this build, so their headers and archives are available at build time.
set(HAVE_ZLIB 1 PARENT_SCOPE)
set(HAVE_LIBXML2 1 PARENT_SCOPE)
set(Z3_LIBRARIES LLVMZ3 PARENT_SCOPE)

# Keep the archives private to the SDK, including inside LLVM's CMake exports.
function(llvm_dependency target name source license)
    set_property(DIRECTORY "${source}" PROPERTY EXCLUDE_FROM_ALL TRUE)
    set_target_properties(${target} PROPERTIES
        ARCHIVE_OUTPUT_DIRECTORY "${LLVM_LIBRARY_DIR}"
        ARCHIVE_OUTPUT_NAME LLVM_${name}
        PREFIX "${CMAKE_STATIC_LIBRARY_PREFIX}"
        DEBUG_POSTFIX ""
        RELEASE_POSTFIX ""
        EXPORT_NAME LLVM${name}
        PUBLIC_HEADER ""
    )
    get_target_property(includes ${target} INTERFACE_INCLUDE_DIRECTORIES)
    list(FILTER includes EXCLUDE REGEX "INSTALL_INTERFACE")
    set_property(TARGET ${target} PROPERTY INTERFACE_INCLUDE_DIRECTORIES "${includes}")
    set_property(GLOBAL APPEND PROPERTY LLVM_EXPORTS ${target})
    install(FILES "${license}" DESTINATION "licenses/${name}" COMPONENT llvm-dependencies)

    # Only lldELF still links the compression archives directly in a shared SDK.
    if(LLVM_LINK_LLVM_DYLIB AND NOT name MATCHES "^(Zlib|Zstd)$")
        return()
    endif()
    install(TARGETS ${target} EXPORT LLVMExports COMPONENT llvm-dependencies
        ARCHIVE DESTINATION lib
        ${ARGN}
    )
endfunction()

llvm_dependency(zlibstatic Zlib "${zlib_SOURCE_DIR}" "${zlib_SOURCE_DIR}/LICENSE")
llvm_dependency(LLVMZstd Zstd "${zstd_SOURCE_DIR}/build/cmake" "${zstd_SOURCE_DIR}/LICENSE")
llvm_dependency(LibXml2 Xml2 "${libxml2_SOURCE_DIR}" "${libxml2_SOURCE_DIR}/Copyright")

# Z3's object libraries inject their dependencies into every downstream archive via INTERFACE_LINK_LIBRARIES_DIRECT.
# Only the system libraries are needed once those objects have been collected in libz3.
set_property(TARGET libz3 PROPERTY INTERFACE_LINK_LIBRARIES "$<LINK_ONLY:z3_common>")
set_property(TARGET z3_common PROPERTY EXPORT_NAME LLVMZ3Common)
set_property(GLOBAL APPEND PROPERTY LLVM_EXPORTS z3_common)
if(NOT LLVM_LINK_LLVM_DYLIB)
    install(TARGETS z3_common EXPORT LLVMExports)
endif()
llvm_dependency(libz3 Z3 "${z3_SOURCE_DIR}" "${z3_SOURCE_DIR}/LICENSE.txt"
    FILE_SET c_headers DESTINATION include/z3
    FILE_SET cxx_headers DESTINATION include/z3
    FILE_SET generated_headers DESTINATION include/z3
)
