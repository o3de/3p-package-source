/*
 * Copyright (c) Contributors to the Open 3D Engine Project.
 * For complete copyright and license terms please see the LICENSE at the root of this distribution.
 *
 * SPDX-License-Identifier: Apache-2.0 OR MIT
 *
 */

#include <clang/Frontend/FrontendActions.h>
#include <clang/Tooling/Tooling.h>
#include <memory>

int main()
{
    if (clang::tooling::runToolOnCode(std::make_unique<clang::SyntaxOnlyAction>(), "int main() { return 0; }"))
    {
        return 0;
    }
    return 1;
}
