#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

cmake_minimum_required(VERSION 3.25)
project(LLVMConsumer LANGUAGES C CXX)

enable_testing()
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

if(MSVC)
    set(CMAKE_COMPILE_WARNING_AS_ERROR ON)
    add_link_options(/INCREMENTAL:NO)
endif()

list(PREPEND CMAKE_MODULE_PATH "${LLVM_PACKAGE_ROOT}")

# Exercise discovery from separate consumers with their own settings.
block()
    set(module_path "${CMAKE_MODULE_PATH}")
    set(CMAKE_MSVC_RUNTIME_LIBRARY MultiThreadedDLL)
    set(CMAKE_MAP_IMPORTED_CONFIG_PROFILE Profile)
    find_package(LLVM 23.1.8 EXACT MODULE REQUIRED COMPONENTS ClangTooling ClangTidy ClangTidyMain StaticAnalyzer LibClang)
    if(NOT CMAKE_MODULE_PATH STREQUAL module_path OR NOT CMAKE_MSVC_RUNTIME_LIBRARY STREQUAL "MultiThreadedDLL"
        OR NOT CMAKE_MAP_IMPORTED_CONFIG_PROFILE STREQUAL "Profile")
        message(FATAL_ERROR "LLVM discovery changed the consumer's CMake settings.")
    endif()
endblock()

find_package(LLVM MODULE QUIET COMPONENTS MissingComponent)
if(LLVM_FOUND)
    message(FATAL_ERROR "LLVM accepted a missing component on a repeated lookup.")
endif()

find_package(LLVM MODULE REQUIRED COMPONENTS
    clang++ clang-cl clang-dxc clang-tidy lld ClangTidyPlugin
    LLVMCore LLVMWindowsManifest clangTooling clangStaticAnalyzerFrontend lldELF
)
if(NOT LLVM_FOUND OR NOT LLVM_ClangTidyPlugin_FOUND OR NOT LLVM_VERSION)
    message(FATAL_ERROR "Repeated LLVM discovery did not return the package version and component results.")
endif()

if(WIN32)
    file(GLOB debug_tools "${LLVM_PACKAGE_ROOT}/LLVM/Debug/bin/*.exe")
    if(debug_tools)
        message(FATAL_ERROR "Unexpected Debug executables: ${debug_tools}")
    endif()
    foreach(target IN ITEMS LLVMCore clangTooling clangTidyMain clangStaticAnalyzerFrontend lldELF libclang)
        get_target_property(location ${target} IMPORTED_LOCATION_DEBUG)
        if(NOT location)
            message(FATAL_ERROR "Missing Debug library for ${target}.")
        endif()
    endforeach()
endif()

# Shared SDKs resolve component names through the dylibs without shipping duplicate archives.
get_target_property(llvm_type 3rdParty::LLVM TYPE)
if(llvm_type STREQUAL "SHARED_LIBRARY")
    get_target_property(llvm_location 3rdParty::LLVM IMPORTED_LOCATION_RELEASE)
    cmake_path(GET llvm_location PARENT_PATH libdir)
    foreach(component IN ITEMS LLVMCore LLVMWindowsManifest clangTooling clangStaticAnalyzerFrontend)
        get_target_property(component_type ${component} TYPE)
        if(NOT component_type STREQUAL "SHARED_LIBRARY")
            message(FATAL_ERROR "${component} does not resolve to a shared library.")
        endif()
    endforeach()
    foreach(archive IN ITEMS LLVM_Z3 LLVM_Xml2 LLVMSupport LLVMCore clangTooling clangStaticAnalyzerFrontend)
        if(EXISTS "${libdir}/${CMAKE_STATIC_LIBRARY_PREFIX}${archive}${CMAKE_STATIC_LIBRARY_SUFFIX}")
            message(FATAL_ERROR "Unexpected static archive in the shared SDK: ${archive}")
        endif()
    endforeach()
endif()

set(expected_targets ARM AArch64 DirectX SPIRV WebAssembly X86)
foreach(backend IN LISTS expected_targets)
    if(NOT backend IN_LIST LLVM_TARGETS_TO_BUILD)
        message(FATAL_ERROR "The LLVM package is missing the ${backend} backend.")
    endif()
endforeach()

add_executable(package-dependencies dependencies.cpp)
target_include_directories(package-dependencies SYSTEM PRIVATE ${LLVM_INCLUDE_DIRS})
target_link_libraries(package-dependencies PRIVATE LLVMWindowsManifest)
add_test(NAME dependencies COMMAND package-dependencies)

add_executable(package-tooling tooling.cpp)
target_link_libraries(package-tooling PRIVATE 3rdParty::LLVM::ClangTooling)
add_test(
    NAME tooling
    COMMAND package-tooling
)

add_executable(package-tidy tidy.cpp check.cpp)
target_link_libraries(package-tidy PRIVATE 3rdParty::LLVM::ClangTidyMain)
set(tidy_test_options "--checks=-*,o3de-llvm-package" "${CMAKE_CURRENT_SOURCE_DIR}/sample.c" -- -xc)
add_test(
    NAME linked-tidy-check
    COMMAND package-tidy ${tidy_test_options}
)

add_library(package-tidy-plugin MODULE check.cpp)
# Exercise the engine's Linux linker policy before applying the plugin usage requirements.
target_link_options(package-tidy-plugin PRIVATE "$<$<PLATFORM_ID:Linux>:LINKER:--no-undefined>")
target_link_libraries(package-tidy-plugin PRIVATE 3rdParty::LLVM::ClangTidyPlugin)
add_test(
    NAME loaded-tidy-check
    COMMAND 3rdParty::LLVM::clang-tidy "--load=$<TARGET_FILE:package-tidy-plugin>" ${tidy_test_options}
)
set_tests_properties(linked-tidy-check loaded-tidy-check PROPERTIES
    PASS_REGULAR_EXPRESSION "O3DE LLVM package check"
    FAIL_REGULAR_EXPRESSION "error:"
)
if(MSVC)
    # A loadable plugin must match the Release clang-tidy host's CRT.
    # The linked check above exercises the same module with the debug CRT.
    set_property(TARGET package-tidy-plugin PROPERTY EXCLUDE_FROM_ALL "$<CONFIG:Debug>")
    set_tests_properties(loaded-tidy-check PROPERTIES DISABLED "$<CONFIG:Debug>")
endif()

add_test(
    NAME analyzer-checks
    COMMAND 3rdParty::LLVM::clang-tidy "--checks=-*,clang-analyzer-core.DivideZero" --list-checks
)
set_tests_properties(analyzer-checks PROPERTIES PASS_REGULAR_EXPRESSION "clang-analyzer-core.DivideZero")

set(native_args)
if(APPLE)
    execute_process(
        COMMAND xcrun --sdk macosx --show-sdk-path
        OUTPUT_VARIABLE sysroot OUTPUT_STRIP_TRAILING_WHITESPACE COMMAND_ERROR_IS_FATAL ANY
    )
    list(APPEND native_args -isysroot "${sysroot}")
    add_test(
        NAME compile-objcxx
        COMMAND 3rdParty::LLVM::clang++ ${native_args} -c "${CMAKE_CURRENT_SOURCE_DIR}/sample.mm"
            -o "$<TARGET_FILE_DIR:package-tooling>/sample-objcxx.o"
    )
endif()
add_test(
    NAME compile-c
    COMMAND 3rdParty::LLVM::clang ${native_args} "${CMAKE_CURRENT_SOURCE_DIR}/sample.c"
        -o "$<TARGET_FILE_DIR:package-tooling>/sample-c${CMAKE_EXECUTABLE_SUFFIX}"
)
add_test(
    NAME compile-cxx
    COMMAND 3rdParty::LLVM::clang++ ${native_args} "${CMAKE_CURRENT_SOURCE_DIR}/sample.cpp"
        -o "$<TARGET_FILE_DIR:package-tooling>/sample-cxx${CMAKE_EXECUTABLE_SUFFIX}"
)
add_test(
    NAME compile-hlsl
    COMMAND "${CMAKE_COMMAND}"
    "-Ddriver=$<TARGET_FILE:3rdParty::LLVM::clang-dxc>"
    "-Dshader=${CMAKE_CURRENT_SOURCE_DIR}/sample.hlsl"
    "-Doutput=$<TARGET_FILE_DIR:package-tooling>/sample.dxil"
    -P "${CMAKE_CURRENT_SOURCE_DIR}/CheckDXIL.cmake"
)

add_test(
    NAME binary-layout
    COMMAND "${CMAKE_COMMAND}"
    "-Dtool=$<TARGET_FILE:3rdParty::LLVM::llvm-config>"
    "-Dreadobj=$<TARGET_FILE:3rdParty::LLVM::llvm-readobj>"
    "-Dlibrary_dir=$<TARGET_FILE_DIR:libclang>"
    "-Dconfig=$<CONFIG>"
    "-Dconsumer=$<TARGET_FILE:package-tooling>"
    -P "${CMAKE_CURRENT_SOURCE_DIR}/CheckSymbols.cmake"
)
