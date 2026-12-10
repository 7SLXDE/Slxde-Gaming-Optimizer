@echo off
setlocal
cd /d "%~dp0"
title Orbit Tune Launcher

where dotnet.exe >nul 2>nul
if errorlevel 1 (
    echo.
    echo Orbit Tune could not find the .NET SDK.
    echo Install the .NET 8 SDK, then run this launcher again.
    echo https://dotnet.microsoft.com/download/dotnet/8.0
    echo.
    pause
    exit /b 1
)

if not exist "%~dp0Gui\SlxdeOptimizer.App\SlxdeOptimizer.App.csproj" (
    echo.
    echo The Orbit Tune project files are missing.
    echo Extract the complete ZIP before running this launcher.
    echo.
    pause
    exit /b 1
)

set "ORBIT_PROJECT=%~dp0Gui\SlxdeOptimizer.App\SlxdeOptimizer.App.csproj"
set "ORBIT_APP=%~dp0Gui\SlxdeOptimizer.App\bin\Release\net8.0-windows\OrbitTune.exe"

if not exist "%~dp0Tools\AMD\OrbitTune.AmdBridge.exe" (
    echo.
    echo NOTE: Advanced AMD Adrenalin settings need the optional native bridge.
    echo Run BUILD-AMD-BRIDGE.bat once if you want to use that page.
    echo Orbit Tune will still run normally without it.
    echo.
)

echo Preparing Orbit Tune...
dotnet build "%ORBIT_PROJECT%" -c Release --nologo --verbosity minimal

if errorlevel 1 (
    echo.
    echo Orbit Tune did not start. Send a screenshot of the error above.
    echo.
    pause
    exit /b 1
)

if not exist "%ORBIT_APP%" (
    echo.
    echo The build completed but Orbit Tune was not found.
    echo Send a screenshot of this window.
    echo.
    pause
    exit /b 1
)

echo Launching Orbit Tune...
start "" "%ORBIT_APP%"

endlocal
