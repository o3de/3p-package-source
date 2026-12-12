#!/bin/bash

# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT

set -e

# Install the python build artifacts
cp -r temp/build/python/{include,bin,lib,share} "$TARGET_INSTALL_ROOT/"
cp temp/build/python/{LICENSE,LICENSE.LIBFFI,LICENSE.LIBMPDEC,LICENSE.OPENSSL,LICENSE.ZSTD} "$TARGET_INSTALL_ROOT/"

# Install additional cmake files
cp python-config-version.cmake linux_x64/python-config.cmake "$TARGET_INSTALL_ROOT/../"
