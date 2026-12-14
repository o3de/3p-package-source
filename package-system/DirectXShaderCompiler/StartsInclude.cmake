#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

if(APPLE)
    # DXC's StringRef specializes a standard type trait that newer libc++ headers reject.
    include(CheckCXXCompilerFlag)
    check_cxx_compiler_flag("-Winvalid-specialization" DXC_HAS_INVALID_SPECIALIZATION_WARNING)
    if(DXC_HAS_INVALID_SPECIALIZATION_WARNING)
        add_compile_options("$<$<COMPILE_LANGUAGE:CXX>:-Wno-invalid-specialization>")
    endif()
endif()
