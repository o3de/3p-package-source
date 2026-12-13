/*
 * Copyright (c) Contributors to the Open 3D Engine Project.
 * For complete copyright and license terms please see the LICENSE at the root of this distribution.
 *
 * SPDX-License-Identifier: Apache-2.0 OR MIT
 *
 */

#include <clang-tidy/ClangTidyCheck.h>
#include <clang-tidy/ClangTidyModule.h>
#include <clang/ASTMatchers/ASTMatchFinder.h>

class PackageCheck final
    : public clang::tidy::ClangTidyCheck
{
public:
    using ClangTidyCheck::ClangTidyCheck;

    void registerMatchers(clang::ast_matchers::MatchFinder* finder) override
    {
        using namespace clang::ast_matchers;
        finder->addMatcher(functionDecl(isDefinition(), hasName("main")).bind("entry"), this);
    }

    void check(const clang::ast_matchers::MatchFinder::MatchResult& result) override
    {
        diag(result.Nodes.getNodeAs<clang::FunctionDecl>("entry")->getLocation(), "O3DE LLVM package check");
    }
};

class PackageModule final
    : public clang::tidy::ClangTidyModule
{
public:
    void addCheckFactories(clang::tidy::ClangTidyCheckFactories& factories) override
    {
        factories.registerCheck<PackageCheck>("o3de-llvm-package");
    }
};

clang::tidy::ClangTidyModuleRegistry::Add<PackageModule> registry("o3de-llvm", "O3DE LLVM package smoke test");
