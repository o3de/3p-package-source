/*
 * Copyright (c) Contributors to the Open 3D Engine Project.
 * For complete copyright and license terms please see the LICENSE at the root of this distribution.
 *
 * SPDX-License-Identifier: Apache-2.0 OR MIT
 *
 */

#include <llvm/ADT/SmallVector.h>
#include <llvm/Config/llvm-config.h>
#include <llvm/Support/Compression.h>
#include <llvm/Support/MemoryBuffer.h>
#include <llvm/WindowsManifest/WindowsManifestMerger.h>

#if defined(_WIN32) == defined(LLVM_WITH_Z3)
#   error "Only the shared LLVM SDKs should include Z3."
#endif
#ifdef LLVM_WITH_Z3
#   include <llvm/Support/SMTAPI.h>
#endif

int main()
{
    using namespace llvm;
    using namespace llvm::compression;

    ExitOnError check;
    const uint8_t input[] = { 1, 2, 3, 4, 1, 2, 3, 4 };
    for (Format format : { Format::Zlib, Format::Zstd })
    {
        if (const char* reason = getReasonIfUnsupported(format))
        {
            errs() << reason << '\n';
            return 1;
        }
        SmallVector<uint8_t> compressed;
        SmallVector<uint8_t> output;
        compress(format, input, compressed);
        check(decompress(format, compressed, output, sizeof(input)));
        if (ArrayRef<uint8_t>(output) != ArrayRef<uint8_t>(input))
        {
            return 1;
        }
    }

    windows_manifest::WindowsManifestMerger merger;
    check(merger.merge(MemoryBufferRef("<assembly manifestVersion=\"1.0\"/>", "test.manifest")));
    if (!merger.getMergedManifest())
    {
        return 1;
    }

#ifdef LLVM_WITH_Z3
    auto solver = CreateZ3Solver();
    solver->addConstraint(solver->mkBoolean(false));
    if (solver->check() != false)
    {
        return 1;
    }
#endif
    return 0;
}
