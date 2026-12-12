@echo off
setlocal DisableDelayedExpansion
set "NoDefaultCurrentDirectoryInExePath=1"
title Junkyard Heat - Maincloud
pushd "%~dp0" || exit /b 1
if not exist ".\carcombat.wasm" goto missing
echo Junkyard Heat @VERSION@ - database owner only
echo.
echo This will publish the server to https://maincloud.spacetimedb.com
echo Database  junkyard-heat
echo.
echo First sign in with spacetime login in PowerShell.
echo If updating, stop play and confirm the database belongs to you.
echo Cancel if the CLI proposes a breaking change or a data reset.
echo.
"%SystemRoot%\System32\choice.exe" /C YN /M "Publish to Maincloud now"
if errorlevel 2 goto cancel
if not errorlevel 1 goto cancel
spacetime.exe publish junkyard-heat --server https://maincloud.spacetimedb.com --bin-path .\carcombat.wasm --delete-data=never --no-config
if errorlevel 1 goto failed
echo.
echo Published. Open Online in Junkyard Heat to host a room.
popd
pause
exit /b 0

:missing
echo Extract all files from the Maincloud ZIP into a new folder first.
goto done
:cancel
echo Cancelled.
goto done
:failed
echo Check the message above. See READ ME.txt for setup and recovery.
:done
popd
pause
exit /b 1
