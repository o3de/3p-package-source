#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

include(FindPackageHandleStandardArgs)

block(PROPAGATE
    LLVM_CONFIG LLVM_FOUND LLVM_VERSION LLVM_PACKAGE_VERSION
    LLVM_TARGETS_TO_BUILD LLVM_AVAILABLE_LIBS LLVM_NATIVE_ARCH LLVM_TARGETS_WITH_JIT LLVM_ALL_TARGETS
    LLVM_INCLUDE_DIRS LLVM_DEFINITIONS LLVM_TOOLS_BINARY_DIR LLVM_CMAKE_DIR
)
    # Set defaults before importing so transitive dependencies get the same mappings.
    set(CMAKE_MAP_IMPORTED_CONFIG_DEBUG RELEASE)
    set(CMAKE_MAP_IMPORTED_CONFIG_MINSIZEREL RELEASE)
    set(CMAKE_MAP_IMPORTED_CONFIG_PROFILE RELEASE)
    set(CMAKE_MAP_IMPORTED_CONFIG_RELEASE RELEASE)
    set(CMAKE_MAP_IMPORTED_CONFIG_RELWITHDEBINFO RELEASE)

    # Windows supplies Debug libraries for the debug CRT. All tools use Release.
    file(REAL_PATH "${CMAKE_CURRENT_LIST_DIR}/LLVM" prefix)
    set(debug_exports "")
    if(IS_DIRECTORY "${prefix}/Release")
        set(debug_prefix "${prefix}/Debug")
        string(APPEND prefix "/Release")
        set(debug_exports llvm/LLVMExports-debug.cmake clang/ClangTargets-debug.cmake lld/LLDTargets-debug.cmake)
        list(TRANSFORM debug_exports PREPEND "${debug_prefix}/lib/cmake/")
        set(CMAKE_MAP_IMPORTED_CONFIG_DEBUG DEBUG RELEASE)
    endif()

    set(LLVM_DIR "${prefix}/lib/cmake/llvm")
    set(Clang_DIR "${prefix}/lib/cmake/clang")
    set(LLD_DIR "${prefix}/lib/cmake/lld")
    find_package(LLVM CONFIG QUIET GLOBAL NO_DEFAULT_PATH)
    if(LLVM_FOUND)
        # LLVMConfig skips its exports if another LLVM installation already declared LLVMSupport.
        get_target_property(support LLVMSupport IMPORTED_LOCATION_RELEASE)
        cmake_path(GET support PARENT_PATH libdir)
        file(REAL_PATH "${libdir}/.." imported_prefix)
        if(imported_prefix STREQUAL prefix)
            find_package(Clang CONFIG QUIET GLOBAL NO_DEFAULT_PATH)
            find_package(LLD CONFIG QUIET GLOBAL NO_DEFAULT_PATH)
        else()
            set(LLVM_NOT_FOUND_MESSAGE "LLVM targets from another installation are already loaded.")
            set(LLVM_FOUND FALSE)
        endif()
        foreach(export IN LISTS debug_exports)
            if(NOT EXISTS "${export}")
                set(LLVM_FOUND FALSE)
                set(LLVM_NOT_FOUND_MESSAGE "Missing ${export}.")
                break()
            endif()
        endforeach()
    endif()

    set(drivers
        clang++
        clang-cl
        clang-dxc
    )
    set(tools
        clang
        clang-tidy
        clang-format
        clangd
        clang-scan-deps
        lld
        llvm-config
        llvm-readobj
    )
    set(components
        ClangTooling
        StaticAnalyzer
        ClangTidy
        ClangTidyMain
        LibClang
        ${drivers}
        ${tools}
        ${LLVM_AVAILABLE_LIBS}
        ${CLANG_EXPORTED_TARGETS}
        ${LLD_EXPORTED_TARGETS}
    )

    if(TARGET clang-tidy)
        get_target_property(tidy_exports clang-tidy ENABLE_EXPORTS)
        if(tidy_exports)
            list(APPEND components ClangTidyPlugin)
        endif()
    endif()
    foreach(component IN LISTS LLVM_FIND_COMPONENTS)
        set(LLVM_${component}_FOUND FALSE)
        if(component IN_LIST components)
            set(LLVM_${component}_FOUND TRUE)
        endif()
        set(LLVM_${component}_FOUND "${LLVM_${component}_FOUND}" PARENT_SCOPE)
    endforeach()

    find_package_handle_standard_args(
        LLVM CONFIG_MODE
        REQUIRED_VARS LLVM_FOUND Clang_FOUND LLD_FOUND
        HANDLE_COMPONENTS
        HANDLE_VERSION_RANGE
        REASON_FAILURE_MESSAGE "${LLVM_NOT_FOUND_MESSAGE}"
    )

    if(LLVM_FOUND AND NOT TARGET 3rdParty::LLVM)
        if(debug_exports)
            # The Debug export fragments use _IMPORT_PREFIX to extend the same imported targets.
            set(_IMPORT_PREFIX "${debug_prefix}")
            foreach(export IN LISTS debug_exports)
                include("${export}")
            endforeach()
            foreach(target IN LISTS _cmake_import_check_targets)
                foreach(file IN LISTS _cmake_import_check_files_for_${target})
                    if(NOT EXISTS "${file}")
                        message(FATAL_ERROR "The LLVM Debug installation is missing ${file}.")
                    endif()
                endforeach()
            endforeach()
        endif()

        if(LLVM_LINK_LLVM_DYLIB AND CLANG_LINK_CLANG_DYLIB)
            target_link_libraries(clang-cpp INTERFACE LLVM)
            add_library(3rdParty::LLVM ALIAS LLVM)
            add_library(3rdParty::LLVM::ClangTooling ALIAS clang-cpp)
            add_library(3rdParty::LLVM::StaticAnalyzer ALIAS clang-cpp)
            set(libraries LLVM clang-cpp)
            set(plugin_library clang-cpp)
        else()
            add_library(3rdParty::LLVM ALIAS LLVMCore)
            add_library(3rdParty::LLVM::ClangTooling ALIAS clangTooling)
            add_library(3rdParty::LLVM::StaticAnalyzer ALIAS clangStaticAnalyzerFrontend)
            set(libraries LLVMCore clangTooling clangStaticAnalyzerFrontend clangASTMatchers)
            set(plugin_library clangASTMatchers)
        endif()

        if(tidy_exports)
            # Resolve matcher globals before importing functions from the host.
            # ENABLE_EXPORTS lets CMake select the import library or bundle loader.
            add_library(3rdParty::LLVM::ClangTidyPlugin INTERFACE IMPORTED GLOBAL)
            target_link_libraries(3rdParty::LLVM::ClangTidyPlugin INTERFACE ${plugin_library} clang-tidy)
            # On Linux the running clang-tidy resolves the plugin's references to its API.
            target_link_options(3rdParty::LLVM::ClangTidyPlugin INTERFACE "$<$<PLATFORM_ID:Linux>:LINKER:-z,undefs>")
            # The host already loads LLVM and Clang. Don't stage another copy beside each plugin.
            set_property(TARGET 3rdParty::LLVM::ClangTidyPlugin PROPERTY LY_SYSTEM_LIBRARY TRUE)
        endif()

        # clangTidyUtils links clangTidy transitively.
        add_library(3rdParty::LLVM::ClangTidy ALIAS clangTidyUtils)
        add_library(3rdParty::LLVM::ClangTidyMain ALIAS clangTidyMain)
        add_library(3rdParty::LLVM::LibClang ALIAS libclang)

        # LLVM supplies these usage requirements as variables instead of target properties.
        separate_arguments(definitions NATIVE_COMMAND "${LLVM_DEFINITIONS}")
        foreach(target IN ITEMS ${libraries} clangTidyUtils clangTidyMain libclang)
            target_include_directories(${target} SYSTEM INTERFACE "${LLVM_INCLUDE_DIRS}")
            target_compile_definitions(${target} INTERFACE ${definitions})
        endforeach()

        foreach(tool IN LISTS tools)
            add_executable(3rdParty::LLVM::${tool} ALIAS ${tool})
        endforeach()

        # These drivers select their mode from argv[0] and have no upstream CMake target.
        foreach(driver IN LISTS drivers)
            add_executable(3rdParty::LLVM::${driver} IMPORTED GLOBAL)
            set_target_properties(3rdParty::LLVM::${driver} PROPERTIES
                IMPORTED_CONFIGURATIONS RELEASE
                IMPORTED_LOCATION_RELEASE "${LLVM_TOOLS_BINARY_DIR}/${driver}${CMAKE_EXECUTABLE_SUFFIX}"
            )
        endforeach()
    endif()
endblock()
