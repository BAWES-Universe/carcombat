@echo off
setlocal DisableDelayedExpansion
set "NoDefaultCurrentDirectoryInExePath=1"
title Junkyard Heat - Windows x64 build
pushd "%~dp0" || exit /b 1
echo Junkyard Heat   /   Windows x64
echo.
echo Requires Python 3.10 or newer. Setup also needs NSIS 3.
echo The first build downloads and verifies the official Godot tools.
echo Later builds reuse them from .release-cache.
echo.
"%SystemRoot%\System32\choice.exe" /C 12 /M "1 Setup and portable ZIP    2 Portable ZIP only"
if errorlevel 3 goto fail
if not errorlevel 1 goto fail
set "options="
if errorlevel 2 set "options=--portable-only"
set "python=py -3"
py -3 -c "import sys; sys.exit(sys.version_info < (3,10))" >nul 2>&1
if not errorlevel 1 goto build
set "python=python"
python -c "import sys; sys.exit(sys.version_info < (3,10))" >nul 2>&1
if errorlevel 1 goto missing
:build
%python% -B tools\release\build.py %options%
if errorlevel 1 goto fail
echo.
echo Ready. See build\dist and SHA256SUMS.txt for this build's files.
start "" "%SystemRoot%\explorer.exe" "%CD%\build\dist"
popd
pause
exit /b 0
:missing
echo Please install Python 3.10 or newer from python.org with the Python launcher.
:fail
echo Build stopped. Check the messages above and docs\WINDOWS.md.
popd
pause
exit /b 1
