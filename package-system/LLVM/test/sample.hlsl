/*
 * Copyright (c) Contributors to the Open 3D Engine Project.
 * For complete copyright and license terms please see the LICENSE at the root of this distribution.
 *
 * SPDX-License-Identifier: Apache-2.0 OR MIT
 *
 */

RWBuffer<uint> output : register(u0);

[numthreads(1, 1, 1)]
void main(uint thread : SV_GroupIndex)
{
    output[thread] = 42;
}
