@setlocal
@echo off

REM
REM Copyright (c) Contributors to the Open 3D Engine Project.
REM For complete copyright and license terms please see the LICENSE at the root of this distribution.
REM 
REM SPDX-License-Identifier: Apache-2.0 OR MIT
REM
REM

set "ScriptDir=%~dp0"
if not defined TARGET_INSTALL_ROOT (
    echo Use Scripts\extras\pull_and_build_from_git.py with --platform-name windows-x64.
    exit /b 1
)

set "python_src=%TEMP_FOLDER%\src"
set "openssl_root=%DOWNLOADED_PACKAGE_FOLDERS%"
if not exist "%openssl_root%\include\openssl\ssl.h" (
    echo Expected the OpenSSL package in DOWNLOADED_PACKAGE_FOLDERS.
    exit /b 1
)

rem dont allow python to read pip packages from user's local folder
set PYTHONNOUSERSITE=1

echo Building python from source - Basic requirements:
echo     - Visual Studio 2022 with the Python native development component installed.
echo     - git installed
echo. 
echo  ... This will take about 10 minutes ...
echo.

set vswhere_location=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer

echo adding %vswhere_location% to PATH
set PATH=%vswhere_location%;%PATH%

for /f "tokens=*" %%i in ('vswhere -version [17.0^,18.0^) -property installationPath') do set VS2022_LOCATION=%%i

echo Using Visual Studio: %VS2022_LOCATION%

if NOT exist "%VS2022_LOCATION%\Common7\Tools\vsdevcmd.bat" (

    IF NOT DEFINED VCINSTALLDIR (
        echo Unable to find Visual Studio 2022 and the Visual Studio environment has not been set up
        exit /B 1
    ) ELSE (
        echo Unable to find Visual Studio 2022 but found Visual Studio installed at %VCINSTALLDIR%
    )
 ) ELSE (
    call "%VS2022_LOCATION%\Common7\Tools\vsdevcmd.bat"
)

cd /d "%python_src%" || exit /b 1

rem Keep PCbuild from embedding the parent repository's Git revision in Python.
set "GIT_CEILING_DIRECTORIES=%TEMP_FOLDER%"
git apply --ignore-whitespace "%ScriptDir%openssl.patch" "%ScriptDir%sqlite.patch" || exit /b 1
set "opensslOutDir=%openssl_root%\"
set "SkipCopySSLDLL=true"

echo building debug...
call .\PCbuild\build.bat -p x64 -d "/p:PlatformToolset=v143" || exit /b 1
echo building release with profile-guided optimization...
call .\PCbuild\build.bat -p x64 --pgo "/p:PlatformToolset=v143" || exit /b 1

echo creating the installation image...
rem We'll actually use the real python dist builder to do this:
.\PCBuild\amd64\python.exe .\PC\layout\main.py --copy "%TARGET_INSTALL_ROOT%" -v -d --include-stable --include-pip --include-tcltk --include-idle --include-tools --include-venv --include-dev --include-launchers --include-symbols
if %ERRORLEVEL% NEQ 0 (
  echo "Failed to call python's layout script (debug)"
  exit /B 1
)

.\PCBuild\amd64\python.exe .\PC\layout\main.py --copy "%TARGET_INSTALL_ROOT%" -v --include-stable --include-pip --include-tcltk --include-idle --include-tools --include-venv --include-dev --include-launchers --include-symbols
if %ERRORLEVEL% NEQ 0 (
  echo "Failed to call python's layout script (release)"
  exit /B 1
)

echo installing PIP...
"%TARGET_INSTALL_ROOT%\python.exe" -m ensurepip --upgrade
if %ERRORLEVEL% NEQ 0 (
  echo Failed to ensure pip is present.
  exit /B 1
)
rem Keep IANA time zone data available to embedded interpreters and virtual environments.
"%TARGET_INSTALL_ROOT%\python.exe" -I -m pip --isolated install --disable-pip-version-check ^
    --no-deps --no-compile --only-binary=:all: --require-hashes ^
    --target "%TARGET_INSTALL_ROOT%\Lib" -r "%ScriptDir%requirements.txt" || exit /b 1

rem Precompile the default bytecode only. PC\layout --precompile also ships -O and -OO copies.
"%TARGET_INSTALL_ROOT%\python.exe" -I -m compileall -q -f --invalidation-mode checked-hash ^
    -s "%TARGET_INSTALL_ROOT%" "%TARGET_INSTALL_ROOT%\Lib" || exit /b 1

echo copying licenses and debug symbols...
copy "%python_src%\externals\zstd-1.6.0\LICENSE" "%TARGET_INSTALL_ROOT%\LICENSE.ZSTD" || exit /b 1
copy "%openssl_root%\LICENSE.txt" "%TARGET_INSTALL_ROOT%\LICENSE.OPENSSL" || exit /b 1
set ROBOCOPY_OPTIONS=/NJH /NJS /NP /NDL
robocopy "%python_src%\PCbuild\amd64" "%TARGET_INSTALL_ROOT%" Python*.pdb %ROBOCOPY_OPTIONS%
if errorlevel 8 exit /b 1

for %%F in ("%TARGET_INSTALL_ROOT%\python*.exe" "%TARGET_INSTALL_ROOT%\python*.dll" "%TARGET_INSTALL_ROOT%\DLLs\*.pyd") do (
  if not exist "%%~dpnF.pdb" (
    echo Missing debug information: %%~fF
    exit /b 1
  )
)

cd /d "%TARGET_INSTALL_ROOT%" || exit /b 1
"%TARGET_INSTALL_ROOT%\python.exe" -IB "%ScriptDir%..\quick_validate_python.py" || exit /b 1
"%TARGET_INSTALL_ROOT%\python_d.exe" -IB "%ScriptDir%..\quick_validate_python.py" || exit /b 1

exit /B 0
