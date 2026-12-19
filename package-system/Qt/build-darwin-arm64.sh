#!/bin/bash

#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT
#

set -euo pipefail

# Limit Ninja jobs lower to avoid out of memory issues build qtwebengine
export NINJAJOBS=-j12
MAKE_FLAGS=-j32

# TEMP_FOLDER and TARGET_INSTALL_ROOT get set from the pull_and_build_from_git.py script
BUILD_PATH=$TEMP_FOLDER/build
QT_SOURCE_ROOT=$TEMP_FOLDER/src
if [[ ! -f "${DOWNLOADED_PACKAGE_FOLDERS}/FindOpenSSL.cmake" ]]; then
    echo "Required OpenSSL package not found: ${DOWNLOADED_PACKAGE_FOLDERS}"
    exit 1
fi

QTARRAY="qtbase,qtimageformats,qtlanguageserver,qtsvg,qttools,qttranslations,qtwebsockets"
[[ -d $BUILD_PATH ]] || mkdir $BUILD_PATH
cd $BUILD_PATH

_OPTS="-prefix ${TARGET_INSTALL_ROOT} \
    -submodules ${QTARRAY} \
    -skip qtdeclarative \
    -skip qtactiveqt \
    -platform macx-clang \
    -nomake examples \
    -nomake tests \
    -release \
    -separate-debug-info \
    -c++std c++20 \
    -opensource \
    -qt-tiff \
    -qt-zlib \
    -openssl-linked \
    -qt-libjpeg \
    -qt-libpng \
    -qt-webp \
    -no-jasper \
    -mng \
    -no-icu \
    -no-opengl \
    -no-dbus \
    -no-feature-printsupport \
    -no-feature-sql \
    -no-feature-designer \
    -feature-linguist \
    -no-feature-assistant \
    -no-feature-distancefieldgenerator \
    -no-feature-kmap2qmap \
    -no-feature-pixeltool \
    -no-feature-qdbus \
    -no-feature-qdoc \
    -no-feature-qtattributionsscanner \
    -no-feature-qtdiag \
    -no-feature-qtplugininfo \
    -framework \
    -confirm-license \
    -- \
    -DCMAKE_MODULE_PATH=${DOWNLOADED_PACKAGE_FOLDERS} \
    -DFEATURE_force_debug_info=ON \
    -DCMAKE_C_FLAGS_RELEASE_INIT=-g \
    -DCMAKE_CXX_FLAGS_RELEASE_INIT=-g \
    -DCMAKE_OBJCXX_FLAGS_RELEASE_INIT=-g \
    -DCMAKE_INSTALL_MESSAGE=NEVER"

echo Configuring Qt...
${QT_SOURCE_ROOT}/configure ${_OPTS}

cmake --build . --parallel
if [ $? -ne 0 ]
then
    echo "Failed to install QT."
    exit 1
fi

cmake --install . --config Release
if [ $? -ne 0 ]
then
    echo "Failed to install Qt."
    exit 1
fi

echo Qt installed successfully!
