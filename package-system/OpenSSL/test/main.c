/*
 * Copyright (c) Contributors to the Open 3D Engine Project.
 * For complete copyright and license terms please see the LICENSE at the root of this distribution.
 *
 * SPDX-License-Identifier: Apache-2.0 OR MIT
 *
 */

#include <openssl/comp.h>
#include <openssl/crypto.h>
#include <openssl/evp.h>
#include <openssl/ssl.h>

#include <stdio.h>
#include <string.h>

#if OPENSSL_VERSION_MAJOR != EXPECTED_MAJOR \
    || OPENSSL_VERSION_MINOR != EXPECTED_MINOR \
    || OPENSSL_VERSION_PATCH != EXPECTED_PATCH
# error OpenSSL headers do not match the packaged version
#endif

static int check_compression(const char *name, COMP_METHOD *method)
{
    unsigned char input[] = "OpenSSL compression smoke test";
    unsigned char compressed[256];
    unsigned char expanded[sizeof(input)];
    COMP_CTX *context = COMP_CTX_new(method);
    int success = 0;

    if (context != NULL)
    {
        int size = COMP_compress_block(context, compressed, sizeof(compressed), input, sizeof(input));
        if (size > 0)
        {
            int length = COMP_expand_block(context, expanded, sizeof(expanded), compressed, size);
            success = length == (int)sizeof(input) && memcmp(input, expanded, sizeof(input)) == 0;
        }
    }
    COMP_CTX_free(context);

    if (!success)
    {
        fprintf(stderr, "%s compression round trip failed\n", name);
    }

    return success;
}

int main(void)
{
    if (OPENSSL_version_major() != EXPECTED_MAJOR
        || OPENSSL_version_minor() != EXPECTED_MINOR
        || OPENSSL_version_patch() != EXPECTED_PATCH)
    {
        fprintf(stderr, "Unexpected linked OpenSSL version: %s\n", OpenSSL_version(OPENSSL_VERSION));
        return 1;
    }

    SSL_CTX *context = SSL_CTX_new(TLS_method());
    if (context == NULL)
    {
        fprintf(stderr, "Could not create a TLS context\n");
        return 1;
    }
    int record_compression_disabled = (SSL_CTX_get_options(context) & SSL_OP_NO_COMPRESSION) != 0;
    SSL_CTX_free(context);
    if (!record_compression_disabled)
    {
        fprintf(stderr, "TLS record compression is enabled by default\n");
        return 1;
    }

    if (!check_compression("zlib", COMP_zlib_oneshot())
        || !check_compression("Brotli", COMP_brotli_oneshot())
        || !check_compression("Zstandard", COMP_zstd_oneshot()))
    {
        return 1;
    }

    const unsigned char expected_digest[] = {
        0xba, 0x78, 0x16, 0xbf, 0x8f, 0x01, 0xcf, 0xea, 0x41, 0x41, 0x40, 0xde, 0x5d, 0xae, 0x22, 0x23,
        0xb0, 0x03, 0x61, 0xa3, 0x96, 0x17, 0x7a, 0x9c, 0xb4, 0x10, 0xff, 0x61, 0xf2, 0x00, 0x15, 0xad,
    };
    unsigned char digest[EVP_MAX_MD_SIZE];
    size_t digest_size = 0;
    if (!EVP_Q_digest(NULL, "SHA256", NULL, "abc", 3, digest, &digest_size)
        || digest_size != sizeof(expected_digest)
        || memcmp(digest, expected_digest, digest_size) != 0)
    {
        fprintf(stderr, "SHA-256 known-answer test failed\n");
        return 1;
    }

    return 0;
}
