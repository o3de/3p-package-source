@echo off
setlocal enabledelayedexpansion

REM 
REM Copyright (c) Contributors to the Open 3D Engine Project.
REM For complete copyright and license terms please see the LICENSE at the root of this distribution.
REM 
REM SPDX-License-Identifier: Apache-2.0 OR MIT
REM 

REM Set these before running the script
if not defined VCVARS_PATH set VCVARS_PATH="C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat"
if not defined QTARRAY set QTARRAY=qtbase,qtimageformats,qtlanguageserver,qtsvg,qttools,qttranslations,qtwebsockets

REM TEMP_FOLDER and TARGET_INSTALL_ROOT get set from the pull_and_build_from_git.py script
set QT_SOURCE_ROOT=%TEMP_FOLDER%\src
set CHECKS_FAILED=0
for %%P IN (VCVARS_PATH,TEMP_FOLDER,TARGET_INSTALL_ROOT) do (
    if not exist !%%P! (
        echo %%P not found at !%%P!
        set CHECKS_FAILED=1
    )
)

if %CHECKS_FAILED%==1 goto FAILURE

echo Setting up VS2022
call %VCVARS_PATH% amd64

REM The OpenSSL package uses the same archive names for Debug and Release.
set "OPENSSL_ROOT=%DOWNLOADED_PACKAGE_FOLDERS:\=/%/OpenSSL"
if not exist "%OPENSSL_ROOT%/include/openssl/ssl.h" (
    echo Required OpenSSL package not found: "%OPENSSL_ROOT%"
    goto FAILURE
)

REM To prevent max path issues, we go as close as possible to disk root
cd %TEMP_FOLDER%\..\..\..\..\..
rmdir b /S /Q
mkdir b
cd b

set "QT_RELEASE_LINKER_FLAGS=/DEBUG:FULL /INCREMENTAL:NO /OPT:REF /OPT:ICF"

set _OPTS=-prefix %TARGET_INSTALL_ROOT% ^
    -submodules %QTARRAY% ^
    -skip qtdeclarative ^
    -skip qtactiveqt ^
    -platform win32-msvc ^
    -nomake examples ^
    -nomake tests ^
    -debug-and-release ^
    -c++std c++20 ^
    -separate-debug-info ^
    -opensource ^
    -confirm-license ^
    -opengl dynamic ^
    -openssl-linked ^
    -no-dbus ^
    -no-feature-printsupport ^
    -no-feature-sql ^
    -qt-tiff ^
    -qt-zlib ^
    -qt-libjpeg ^
    -qt-libpng ^
    -qt-webp ^
    -jasper ^
    -mng ^
    -no-feature-designer ^
    -feature-linguist ^
    -no-feature-assistant ^
    -no-feature-distancefieldgenerator ^
    -no-feature-kmap2qmap ^
    -no-feature-pixeltool ^
    -no-feature-qdbus ^
    -no-feature-qdoc ^
    -no-feature-qtattributionsscanner ^
    -no-feature-qtdiag ^
    -no-feature-qtplugininfo ^
    -- ^
    -Wno-dev ^
    -DOPENSSL_INCLUDE_DIR="%OPENSSL_ROOT%/include" ^
    -DLIB_EAY_DEBUG="%OPENSSL_ROOT%/debug/lib/libcrypto.lib" ^
    -DSSL_EAY_DEBUG="%OPENSSL_ROOT%/debug/lib/libssl.lib" ^
    -DLIB_EAY_RELEASE="%OPENSSL_ROOT%/lib/libcrypto.lib" ^
    -DSSL_EAY_RELEASE="%OPENSSL_ROOT%/lib/libssl.lib" ^
    -DQT_USE_DEFAULT_CMAKE_OPTIMIZATION_FLAGS=ON ^
    -DCMAKE_C_FLAGS_DEBUG="/MDd /O2 /Zi" ^
    -DCMAKE_CXX_FLAGS_DEBUG="/MDd /O2 /Zi" ^
    -DCMAKE_C_FLAGS_RELEASE_INIT=/Zi ^
    -DCMAKE_CXX_FLAGS_RELEASE_INIT=/Zi ^
    -DCMAKE_EXE_LINKER_FLAGS_RELEASE="%QT_RELEASE_LINKER_FLAGS%" ^
    -DCMAKE_SHARED_LINKER_FLAGS_RELEASE="%QT_RELEASE_LINKER_FLAGS%" ^
    -DCMAKE_MODULE_LINKER_FLAGS_RELEASE="%QT_RELEASE_LINKER_FLAGS%" ^
    -DCMAKE_INSTALL_MESSAGE=NEVER

cmd /c ""%QT_SOURCE_ROOT%\configure.bat" %_OPTS%" || goto FAILURE

cmd /c cmake --build . --parallel || goto FAILURE

cmd /c cmake --install . --config Debug || goto FAILURE
cmd /c cmake --install . --config Release || goto FAILURE

:FINISH
exit

:FAILURE
echo Build failed, see errors above.
exit 1
