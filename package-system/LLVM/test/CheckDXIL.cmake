#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

execute_process(
    COMMAND "${driver}" -T cs_6_0 -E main -Vd -Fo "${output}" "${shader}"
    COMMAND_ERROR_IS_FATAL ANY
)

file(READ "${output}" magic LIMIT 4 HEX)

if(NOT magic STREQUAL "44584243")
    message(FATAL_ERROR "clang-dxc did not produce a DirectX container at ${output}.")
endif()
