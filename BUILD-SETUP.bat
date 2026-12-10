@echo off
setlocal
cd /d "%~dp0"
title Orbit Tune Setup Builder

echo Building the Orbit Tune installer...
echo.

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Installer\Build-Setup.ps1" -InstallInnoSetup -InstallDotNetSdk

if errorlevel 1 (
    echo.
    echo The installer could not be built. Send a screenshot of the error above.
    echo.
    pause
    exit /b 1
)

echo.
echo Finished. Your installer is in:
echo artifacts\installer\Orbit-Tune-Setup.exe
echo.
start "" "%~dp0artifacts\installer"
pause
endlocal
