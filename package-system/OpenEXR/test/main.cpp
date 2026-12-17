/*
 * Copyright (c) Contributors to the Open 3D Engine Project.
 * For complete copyright and license terms please see the LICENSE at the root of this distribution.
 *
 * SPDX-License-Identifier: Apache-2.0 OR MIT
 */

#include <OpenEXR/IlmThreadConfig.h>
#include <OpenEXR/ImfRgbaFile.h>
#include <OpenEXR/ImfThreading.h>

#include <cmath>
#include <iostream>
#include <string>
#include <vector>

static_assert(ILMTHREAD_USE_TBB);

bool CheckHeader(const char* fileName, int height)
{
    Imf::RgbaInputFile file(fileName);
    const auto& window = file.dataWindow();
    return window.max.x - window.min.x + 1 == 256 &&
        window.max.y - window.min.y + 1 == height && file.channels() == Imf::WRITE_RGB;
}

bool RoundTrip(Imf::Compression compression)
{
    constexpr int width = 64;
    constexpr int height = 512;
    constexpr auto path = "roundtrip.exr";
    Imf::Header header(width, height);
    header.compression() = compression;
    std::vector<Imf::Rgba> pixels(width * height, Imf::Rgba(0.25f, 0.5f, 0.75f));
    {
        Imf::RgbaOutputFile output(path, header);
        output.setFrameBuffer(pixels.data(), 1, width);
        output.writePixels(height);
    }

    Imf::RgbaInputFile input(path);
    std::vector<Imf::Rgba> decoded(pixels.size());
    input.setFrameBuffer(decoded.data(), 1, width);
    input.readPixels(0, height - 1);
    for (const auto& pixel : decoded)
    {
        if (std::abs(float(pixel.g) - 0.5f) > 0.02f)
        {
            return false;
        }
    }
    return input.header().compression() == compression;
}

int main(int argc, char** argv)
{
    if (argc != 3 || !CheckHeader(argv[1], 16) || !CheckHeader(argv[2], 256))
    {
        return 1;
    }

    Imf::setGlobalThreadCount(2);
    for (int id = 0; id < Imf::NUM_COMPRESSION_METHODS; ++id)
    {
        auto compression = static_cast<Imf::Compression>(id);
        std::string name;
        Imf::getCompressionNameFromId(compression, name);
        std::cout << "Testing " << name << std::endl;
        if (!RoundTrip(compression))
        {
            return 1;
        }
    }
    return 0;
}
