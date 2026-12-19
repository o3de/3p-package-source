@echo off
setlocal enabledelayedexpansion

REM
REM Copyright (c) Contributors to the Open 3D Engine Project.
REM For complete copyright and license terms please see the LICENSE at the root of this distribution.
REM 
REM SPDX-License-Identifier: Apache-2.0 OR MIT
REM
REM

REM https://doc.qt.io/qtforpython/gettingstarted-windows.html

echo.
echo TEMP_FOLDER=%TEMP_FOLDER%
echo.

REM Attempt to find the visual studio VCVARS path if the ENV is not set. Note: Add more paths if you have other versions of Visual Studio installed.
if not defined VCVARS_PATH (
    if exist "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat" (
        set VCVARS_PATH="C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat"
    ) else if exist "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" (
        set VCVARS_PATH="C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat"
    ) else (
        echo ERROR: Neither Enterprise nor Community version of Visual Studio 2022 found.
        exit /B 1
    )
)

REM TEMP_FOLDER and TARGET_INSTALL_ROOT get set from the pull_and_build_from_git.py script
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

echo "cd src"

echo Setup Python Virtual ENV

set "LOCAL_PYTHON_ROOT=%TEMP_FOLDER%\python-3.15.3-rev1-windows-x64\python"
set "LOCAL_PYTHON_BIN=%LOCAL_PYTHON_ROOT%\python.exe"
set "QT_PATHS=%TEMP_FOLDER%\qt-6.12.1-rev5-windows\qt\bin\qtpaths6.exe"

echo Created Python Virtual ENV

cd %TEMP_FOLDER%
%LOCAL_PYTHON_BIN% -m venv testenv
call testenv\Scripts\activate
call testenv\Scripts\pip.exe install -r %TEMP_FOLDER%\src\requirements.txt
if %ERRORLEVEL% NEQ 0 (
    echo "Failed to create venv"
    exit /B 1
)

cd %TEMP_FOLDER%\src

echo "Installing build dependencies"

ECHO Building PySide6 (Release)

set LLVM_INSTALL_DIR=%TEMP_FOLDER%\libclang-release_20.1.3-based-windows-vs2019_64\libclang
set PATH=%LLVM_INSTALL_DIR%\bin;%PATH%

call %TEMP_FOLDER%\testenv\Scripts\python.exe setup.py install ^
    --qtpaths="%QT_PATHS%" ^
    --ignore-git ^
    --parallel=8 ^
    --build-type=all ^
    --relwithdebinfo ^
    --no-strip ^
    --skip-docs ^
    --log-level=verbose ^
    --limited-api=yes ^
    --skip-modules=OpenGL,OpenGLWidgets,QmlFeatures,Qml,Quick,PrintSupport,Sql,MultimediaWidgets,Pdf,PdfWidgets,Positioning,Location,NetworkAuth,Nfc,WebEngineQuick,Multimedia,QuickControls2,QuickTest,QuickWidgets,UiToolsPrivate,RemoteObjects,Positioning,Scxml,TextToSpeech,3DCore,3DRender,3DInput,3DLogic,3DAnimation,3DExtras,AxContainer
if %ERRORLEVEL% NEQ 0 (
    echo "Failed to build PySide6 (release)"
    exit /B 1
)

REM Debug Python uses different extension names and import libraries on Windows.
set "LOCAL_PYTHON_DEBUG_BIN=%LOCAL_PYTHON_ROOT%\python_d.exe"
if not exist "%LOCAL_PYTHON_DEBUG_BIN%" exit /B 1
set PYTHONPATH=%TEMP_FOLDER%\testenv\Lib\site-packages

ECHO Building PySide6 (Debug)
call "%LOCAL_PYTHON_DEBUG_BIN%" setup.py build ^
    --qtpaths="%QT_PATHS%" ^
    --ignore-git ^
    --parallel=8 ^
    --build-type=all ^
    --debug ^
    --limited-api=no ^
    --skip-packaging ^
    --disable-pyi ^
    --skip-mypy-test ^
    --log-level=verbose ^
    --skip-modules=OpenGL,OpenGLWidgets,QmlFeatures,Qml,Quick,PrintSupport,Sql,MultimediaWidgets,Pdf,PdfWidgets,Positioning,Location,NetworkAuth,Nfc,WebEngineQuick,Multimedia,QuickControls2,QuickTest,QuickWidgets,UiToolsPrivate,RemoteObjects,Positioning,Scxml,TextToSpeech,3DCore,3DRender,3DInput,3DLogic,3DAnimation,3DExtras,AxContainer
if %ERRORLEVEL% NEQ 0 (
    echo "Failed to build PySide6 (debug)"
    exit /B 1
)

exit /B 0
