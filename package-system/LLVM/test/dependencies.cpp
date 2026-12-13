/*
 * Copyright (c) Contributors to the Open 3D Engine Project.
 * For complete copyright and license terms please see the LICENSE at the root of this distribution.
 *
 * SPDX-License-Identifier: Apache-2.0 OR MIT
 *
 */

#include <llvm/ADT/SmallVector.h>
#include <llvm/Support/Compression.h>
#include <llvm/Support/MemoryBuffer.h>
#include <llvm/Support/SMTAPI.h>
#include <llvm/WindowsManifest/WindowsManifestMerger.h>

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

    auto solver = CreateZ3Solver();
    solver->addConstraint(solver->mkBoolean(false));
    if (solver->check() != false)
    {
        return 1;
    }
    return 0;
}
