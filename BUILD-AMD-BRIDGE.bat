@echo off
setlocal
cd /d "%~dp0"
title Orbit Tune AMD Bridge Builder

echo Orbit Tune needs one native AMD helper for advanced Adrenalin settings.
echo This will install CMake and Microsoft C++ Build Tools if they are missing.
echo The C++ tools are a large one-time download and Windows may request permission.
echo.
choice /C YN /N /M "Continue? [Y/N] "
if errorlevel 2 exit /b 0

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Native\AmdAdlxBridge\Build-AmdBridge.ps1" -InstallPrerequisites

if errorlevel 1 (
    echo.
    echo The AMD bridge could not be built. Send a screenshot of the error above.
    echo.
    pause
    exit /b 1
)

echo.
echo AMD driver settings are ready. Restart Orbit Tune.
echo.
pause
endlocal
