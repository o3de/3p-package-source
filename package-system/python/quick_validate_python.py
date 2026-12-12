#
# Copyright (c) Contributors to the Open 3D Engine Project.
# For complete copyright and license terms please see the LICENSE at the root of this distribution.
# 
# SPDX-License-Identifier: Apache-2.0 OR MIT
#
#

# this script is run on built python executables to make sure they function.

print("Python validation started")

import sys
import sysconfig
from contextlib import closing

try:
    import _decimal
    import ctypes
    import decimal
    import tkinter
    import ssl
    import sqlite3
    import encodings
    import tarfile
    import lzma
    import bz2
    from compression import zstd
    import ensurepip
    import pip
    import venv
except Exception as e:
    print("Failed: " + str(e))
    sys.exit(1)

if sys.version_info[:3] != (3, 15, 3):
    print(f"Failed: expected Python 3.15.3, got {sys.version}")
    sys.exit(1)

if sysconfig.get_config_var("Py_GIL_DISABLED"):
    print("Failed: O3DE requires the standard GIL-enabled CPython build")
    sys.exit(1)

if decimal.Decimal is not _decimal.Decimal:
    sys.exit("Failed: decimal is not using the native _decimal extension")

# Exercise libffi's callback trampoline as well as loading _ctypes.
callback = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.c_int)(lambda value: value + 1)
if callback(41) != 42:
    sys.exit("Failed: ctypes callback returned an unexpected result")

if ssl.OPENSSL_VERSION.split()[:2] != ["OpenSSL", "4.1.1"]:
    sys.exit(f"Failed: expected OpenSSL 4.1.1, got {ssl.OPENSSL_VERSION}")

if sqlite3.sqlite_version != "3.53.4":
    sys.exit(f"Failed: expected SQLite 3.53.4, got {sqlite3.sqlite_version}")

# Exercise the library linked to _sqlite3 on each platform.
with closing(sqlite3.connect(":memory:")) as db:
    for module in ("fts4", "fts5", "geopoly"):
        db.execute(f"CREATE VIRTUAL TABLE t_{module} USING {module}(name)")
    db.execute("CREATE VIRTUAL TABLE spatial USING rtree(id, lo, hi)")
    db.execute("SELECT * FROM dbstat LIMIT 1")
    db.execute("SELECT * FROM sqlite_stmt LIMIT 1")
    db.execute("SELECT * FROM bytecode('SELECT 1') LIMIT 1")
    db.execute("SELECT sqlite_offset(name) FROM sqlite_schema")
    db.execute("SELECT json('{}'), sqrt(4), percentile(42, 50), soundex('Python')")

if sys.platform == "win32":
    import zoneinfo
    from importlib.util import cache_from_source
    from pathlib import Path

    zoneinfo.ZoneInfo("America/Denver")
    if not Path(cache_from_source(zoneinfo.__file__, optimization="")).is_file():
        sys.exit("Failed: missing precompiled Windows standard library")

if zstd.zstd_version_info != (1, 6, 0):
    sys.exit(f"Failed: expected zstd 1.6.0, got {zstd.zstd_version}")

print(f"Validated {sys.version}")
print(f"SOABI: {sysconfig.get_config_var('SOABI')}")

print("Validated OK")
sys.exit(0)
