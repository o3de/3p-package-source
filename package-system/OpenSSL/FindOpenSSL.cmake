#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

set(OPENSSL_INCLUDE_DIR "${CMAKE_CURRENT_LIST_DIR}/OpenSSL/include")
set(OPENSSL_LIBS_DIR "${CMAKE_CURRENT_LIST_DIR}/OpenSSL/lib")
set(OPENSSL_CRYPTO_LIBRARY "${OPENSSL_LIBS_DIR}/libcrypto${CMAKE_STATIC_LIBRARY_SUFFIX}")
set(OPENSSL_SSL_LIBRARY "${OPENSSL_LIBS_DIR}/libssl${CMAKE_STATIC_LIBRARY_SUFFIX}")
set(_openssl_bundled_libraries "")
foreach(_openssl_dependency IN ITEMS z brotlienc brotlidec brotlicommon zstd)
    set(_openssl_dependency_file
        "${OPENSSL_LIBS_DIR}/dependencies/${CMAKE_STATIC_LIBRARY_PREFIX}${_openssl_dependency}${CMAKE_STATIC_LIBRARY_SUFFIX}"
    )
    if (NOT EXISTS "${_openssl_dependency_file}")
        set(_openssl_bundled_libraries _openssl_bundled_libraries-NOTFOUND)
        break()
    endif()
    list(APPEND _openssl_bundled_libraries "${_openssl_dependency_file}")
endforeach()
unset(_openssl_dependency)
unset(_openssl_dependency_file)

foreach(_openssl_library IN ITEMS OPENSSL_CRYPTO_LIBRARY OPENSSL_SSL_LIBRARY)
    if (NOT EXISTS "${${_openssl_library}}")
        set(${_openssl_library} "${_openssl_library}-NOTFOUND")
    endif()
endforeach()
unset(_openssl_library)

set(_openssl_version_header "${OPENSSL_INCLUDE_DIR}/openssl/opensslv.h")
set(OPENSSL_VERSION "")
if (EXISTS "${_openssl_version_header}")
    file(
        STRINGS "${_openssl_version_header}" _openssl_version_line
        REGEX [[^#[ \t]*define[ \t]+OPENSSL_VERSION_STR[ \t]+"]]
        LIMIT_COUNT 1
    )
    string(REGEX MATCH [[[0-9]+\.[0-9]+\.[0-9]+]]
        OPENSSL_VERSION "${_openssl_version_line}"
    )
    unset(_openssl_version_line)
else()
    set(OPENSSL_INCLUDE_DIR OPENSSL_INCLUDE_DIR-NOTFOUND)
endif()
unset(_openssl_version_header)
set(OpenSSL_VERSION "${OPENSSL_VERSION}")

include(FindPackageHandleStandardArgs)
find_package_handle_standard_args(
    OpenSSL
    REQUIRED_VARS
        OPENSSL_INCLUDE_DIR
        OPENSSL_CRYPTO_LIBRARY
        OPENSSL_SSL_LIBRARY
        _openssl_bundled_libraries
    VERSION_VAR OPENSSL_VERSION
    HANDLE_VERSION_RANGE
)
if (NOT OpenSSL_FOUND)
    return()
endif()

set(_openssl_crypto_dependencies ${_openssl_bundled_libraries})
unset(_openssl_bundled_libraries)
if (WIN32)
    list(APPEND _openssl_crypto_dependencies ws2_32 gdi32 advapi32 crypt32 user32)
elseif (EMSCRIPTEN)
    list(APPEND _openssl_crypto_dependencies -pthread m)
elseif (CMAKE_SYSTEM_NAME STREQUAL "Linux" OR ANDROID)
    find_package(Threads REQUIRED)
    list(APPEND _openssl_crypto_dependencies ${CMAKE_THREAD_LIBS_INIT} ${CMAKE_DL_LIBS} m)
endif()
set(OPENSSL_CRYPTO_LIBRARIES ${OPENSSL_CRYPTO_LIBRARY} ${_openssl_crypto_dependencies})
set(OPENSSL_SSL_LIBRARIES ${OPENSSL_SSL_LIBRARY} ${OPENSSL_CRYPTO_LIBRARIES})
set(OPENSSL_LIBRARIES ${OPENSSL_SSL_LIBRARIES})

if (NOT TARGET 3rdParty::OpenSSL)
    add_library(OpenSSL::Crypto STATIC IMPORTED GLOBAL)
    add_library(OpenSSL::SSL STATIC IMPORTED GLOBAL)

    set_target_properties(OpenSSL::Crypto PROPERTIES
        IMPORTED_LOCATION "${OPENSSL_CRYPTO_LIBRARY}"
        IMPORTED_LINK_INTERFACE_LANGUAGES C
    )
    set_target_properties(OpenSSL::SSL PROPERTIES
        IMPORTED_LOCATION "${OPENSSL_SSL_LIBRARY}"
        IMPORTED_LINK_INTERFACE_LANGUAGES C
    )

    target_link_libraries(OpenSSL::Crypto INTERFACE ${_openssl_crypto_dependencies})
    target_link_libraries(OpenSSL::SSL INTERFACE OpenSSL::Crypto)

    if (EMSCRIPTEN)
        target_compile_options(OpenSSL::Crypto INTERFACE -pthread)
    endif()

    foreach(_openssl_target IN ITEMS OpenSSL::SSL OpenSSL::Crypto)
        target_include_directories(
            ${_openssl_target}
            SYSTEM INTERFACE "${OPENSSL_INCLUDE_DIR}"
        )
    endforeach()
    unset(_openssl_target)

    add_library(3rdParty::OpenSSL ALIAS OpenSSL::SSL)
endif()
unset(_openssl_crypto_dependencies)
