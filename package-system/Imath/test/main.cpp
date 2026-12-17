/*
 * Copyright (c) Contributors to the Open 3D Engine Project.
 * For complete copyright and license terms please see the LICENSE at the root of this distribution.
 *
 * SPDX-License-Identifier: Apache-2.0 OR MIT
 *
 */

#include <Imath/ImathFun.h>
#include <Imath/half.h>
#include <ImathConfig.h>
#include <half.h>

int main()
{
    const Imath::half value(1.0f);
    const float converted = static_cast<float>(value);
    if (converted != 1.0f || Imath::succf(converted) <= converted)
    {
        return 1;
    }
    return 0;
}
