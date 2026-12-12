#!/bin/bash

# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
#
# SPDX-License-Identifier: Apache-2.0 OR MIT

# Validate the bld path input
BUILD_FOLDER=${DOCKER_BUILD_PATH}
if [ "${BUILD_FOLDER}" == "" ]
then
    echo "Missing required build target folder environment"
    exit 1
elif [ "${BUILD_FOLDER}" == "temp" ]
then
    echo "Build target folder environment cannot be 'temp'"
    exit 1
fi


# Copy the source folder from the read-only $WORKSPACE/temp/src to $WORKSPACE/src
# since the build process will write/modify the source path
SRC_PATH=$WORKSPACE/src
echo "Preparing source folder '${SRC_PATH}'"
cp -r $WORKSPACE/temp/src ${SRC_PATH}


# The package builder supplies the architecture-specific OpenSSL package.
OPENSSL_BASE="${DOWNLOADED_PACKAGE_FOLDERS:?Missing OpenSSL package}/OpenSSL"
echo "Using OpenSSL from $OPENSSL_BASE"


# Match the SQLite source used by CPython's macOS and Windows builds.
SQLITE_PACKAGE=sqlite-autoconf-3530400
SQLITE_ARCHIVE="$WORKSPACE/$SQLITE_PACKAGE.tar.gz"
SQLITE_SHA256=0e9483900e92cd5de8fd48d16bf9200145a61f7fd5be542a5ac81d8a9516eb9c
SQLITE_SRC="$WORKSPACE/$SQLITE_PACKAGE"
SQLITE_BUILD="$WORKSPACE/sqlite"
curl -fsSL "https://www.sqlite.org/2026/$SQLITE_PACKAGE.tar.gz" -o "$SQLITE_ARCHIVE" || exit 1
echo "$SQLITE_SHA256  $SQLITE_ARCHIVE" | sha256sum --check || exit 1
tar -xzf "$SQLITE_ARCHIVE" -C "$WORKSPACE" || exit 1
mkdir -p "$SQLITE_BUILD" || exit 1
(
    cd "$SQLITE_BUILD" &&
    "$SQLITE_SRC/configure" --disable-shared --disable-readline --fts4 --fts5 --rtree \
        CFLAGS="-O2 -fPIC -DSQLITE_ENABLE_GEOPOLY -DSQLITE_SOUNDEX \
                -DSQLITE_ENABLE_DBSTAT_VTAB -DSQLITE_ENABLE_STMTVTAB \
                -DSQLITE_ENABLE_BYTECODE_VTAB -DSQLITE_ENABLE_OFFSET_SQL_FUNC" &&
    make libsqlite3.a
) || exit 1


# Prepare the dependent libffi package from github to use 
LIBFFI_VERSION="v3.4.8"
LIBFFI_GIT_URL="https://github.com/libffi/libffi.git"
LIBFFI_SRC=ffi_src
LIBFFI_SRC_PATH=${WORKSPACE}/${LIBFFI_SRC}
LIBFFI_LIB_PATH=${WORKSPACE}/ffi_lib

echo "Clone and build libFFI statically from ${LIBFFI_GIT_URL} / ${LIBFFI_VERSION}"

CMD="git -C ${WORKSPACE} clone ${LIBFFI_GIT_URL} --branch ${LIBFFI_VERSION} --depth 1 ${LIBFFI_SRC}"
echo $CMD
eval $CMD
if [ $? -ne 0 ]
then
    echo "Failed cloning libffi from ${LIBFFI_GIT_URL}"
    exit 1
fi

pushd ${LIBFFI_SRC_PATH}

CMD="./autogen.sh"
echo $CMD
eval $CMD
if [ $? -ne 0 ]
then
    echo "'autogen' failed for libffi at ${LIBFFI_SRC_PATH}"
    exit 1
fi


CMD="./configure --prefix=$LIBFFI_LIB_PATH --enable-shared=no CFLAGS='-fPIC' CPPFLAGS='-fPIC' "
echo $CMD
eval $CMD
if [ $? -ne 0 ]
then
    echo "'configure' failed for libffi at ${LIBFFI_SRC_PATH}"
    exit 1
fi

CMD="make install"
echo $CMD
eval $CMD
if [ $? -ne 0 ]
then
    echo "'configure' failed for libffi at ${LIBFFI_SRC_PATH}"
    exit 1
fi

popd

ZSTD_VERSION="1.6.0"
ZSTD_ARCHIVE="zstd-${ZSTD_VERSION}.tar.gz"
ZSTD_ARCHIVE_SHA256="2ba599ae2a257976278e7e71e998433a387bfd18aa7b78678229fd5d84f5e9b8"
ZSTD_SRC_PATH="${WORKSPACE}/zstd-${ZSTD_VERSION}"
ZSTD_LIB_PATH="${WORKSPACE}/zstd_lib"

curl -fsSL "https://github.com/meta/zstd/releases/download/v${ZSTD_VERSION}/${ZSTD_ARCHIVE}" -o "${WORKSPACE}/${ZSTD_ARCHIVE}" || exit 1
echo "${ZSTD_ARCHIVE_SHA256}  ${WORKSPACE}/${ZSTD_ARCHIVE}" | sha256sum --check || exit 1
tar -xzf "${WORKSPACE}/${ZSTD_ARCHIVE}" -C "${WORKSPACE}" || exit 1
make -C "${ZSTD_SRC_PATH}/lib" libzstd.a-release CFLAGS="-O3 -fPIC" || exit 1
make -C "${ZSTD_SRC_PATH}/lib" install-static install-includes PREFIX="${ZSTD_LIB_PATH}" || exit 1

# Build CPython from source

echo "Building cpython from source ..."
echo ""

pushd ${SRC_PATH}

cp -r "${OPENSSL_BASE}/lib/pkgconfig" "${WORKSPACE}/openssl_pkgconfig" || exit 1
sed -i "s|^prefix=.*|prefix=${OPENSSL_BASE}|" "${WORKSPACE}/openssl_pkgconfig/"*.pc || exit 1
export PKG_CONFIG_PATH="${WORKSPACE}/openssl_pkgconfig${PKG_CONFIG_PATH:+:${PKG_CONFIG_PATH}}"
export PKG_CONFIG="pkg-config --static"
export LIBFFI_CFLAGS="-I$LIBFFI_LIB_PATH/include"
export LIBFFI_LIBS="$LIBFFI_LIB_PATH/lib/libffi.a"
export LIBSQLITE3_CFLAGS="-I$SQLITE_SRC"
export LIBSQLITE3_LIBS="-L$SQLITE_BUILD $SQLITE_BUILD/libsqlite3.a -Wl,--exclude-libs,libsqlite3.a -lm -ldl -lz -lpthread"
export LIBZSTD_CFLAGS="-I$ZSTD_LIB_PATH/include"
export LIBZSTD_LIBS="$ZSTD_LIB_PATH/lib/libzstd.a -pthread"

# Build from the source with optimizations and shared libs enabled , and override the RPATH and bzip include/lib paths
./configure --prefix=${BUILD_FOLDER}/python\
 --enable-optimizations\
 --with-lto\
 --enable-safety\
 --with-ensurepip=install\
 --without-system-libmpdec\
 --enable-shared LDFLAGS='-Wl,-rpath=\$$ORIGIN:\$$ORIGIN/../lib:\$$ORIGIN/../.. -L../ffi_lib/lib -L../zstd_lib/lib'\
 CPPFLAGS='-I../ffi_lib/include -I../zstd_lib/include' CFLAGS='-g -I../ffi_lib/include -I../zstd_lib/include'
if [ $? -ne 0 ]
then
    echo "'configure' failed for cpython at ${SRC_PATH}"
    exit 1
fi

# Both Linux builders provide every applicable optional extension.
export PYTHONSTRICTEXTENSIONBUILD=1
CMD="make"
echo $CMD
eval $CMD
if [ $? -ne 0 ]
then
    echo "'make' failed for cpython at ${SRC_PATH}"
    exit 1
fi

CMD="make install"
echo $CMD
eval $CMD
if [ $? -ne 0 ]
then
    echo "'make install' failed for cpython at ${SRC_PATH}"
    exit 1
fi

popd

echo "Preparing additional python files"

# Include notices for Python and its statically linked dependencies.
cp "$SRC_PATH/LICENSE" "$BUILD_FOLDER/python/LICENSE" || exit 1
cp "$LIBFFI_SRC_PATH/LICENSE" "$BUILD_FOLDER/python/LICENSE.LIBFFI" || exit 1
# CPython's bundled libmpdec carries its license in the header's first comment.
sed '/^ \*\//q' "$SRC_PATH/Modules/_decimal/libmpdec/mpdecimal.h" > "$BUILD_FOLDER/python/LICENSE.LIBMPDEC" || exit 1
cp "$OPENSSL_BASE/LICENSE.txt" "$BUILD_FOLDER/python/LICENSE.OPENSSL" || exit 1
cp "$ZSTD_SRC_PATH/LICENSE" "$BUILD_FOLDER/python/LICENSE.ZSTD" || exit 1

# Create a symlink from python -> python3
pushd ${BUILD_FOLDER}/python/bin
ln -s python3 python
popd

# Resolve Python beside each pip launcher after the package is relocated.
python3 - "${BUILD_FOLDER}/python/bin" <<'PY' || exit 1
from pathlib import Path
import sys

header = """#!/bin/sh
'''exec' "$(dirname "$0")/python3" "$0" "$@"
' '''
"""
for script in Path(sys.argv[1]).glob("pip*"):
    _, body = script.read_text().split("\n", 1)
    script.write_text(header + body)
PY

echo ""
echo "--------------- PYTHON WAS BUILT FROM SOURCE ---------------"
echo ""

exit 0
