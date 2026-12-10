param(
    [string]$AdlxVersion = "v1.5",
    [switch]$ForceDownload,
    [switch]$InstallPrerequisites
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$CacheRoot = Join-Path $Root "Native\.cache"
$AdlxCache = Join-Path $CacheRoot "ADLX-$AdlxVersion"
$BuildDir = Join-Path $PSScriptRoot "build"
$OutputDir = Join-Path $Root "Tools\AMD"
$OutputExe = Join-Path $OutputDir "OrbitTune.AmdBridge.exe"

function Refresh-ProcessPath {
    $MachinePath = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $UserPath = [Environment]::GetEnvironmentVariable("Path", "User")
    $env:Path = "$MachinePath;$UserPath"

    $CMakeBin = Join-Path $env:ProgramFiles "CMake\bin"
    if ((Test-Path -LiteralPath $CMakeBin) -and !($env:Path.Split(';') -contains $CMakeBin)) {
        $env:Path = "$CMakeBin;$env:Path"
    }
}

function Test-MsvcBuildTools {
    $VsWhere = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio\Installer\vswhere.exe"
    if (!(Test-Path -LiteralPath $VsWhere)) { return $false }

    $InstallPath = & $VsWhere -latest -products * `
        -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 `
        -property installationPath 2>$null
    return ![string]::IsNullOrWhiteSpace(($InstallPath | Select-Object -First 1))
}

function Install-NativeBuildPrerequisites {
    $Winget = Get-Command "winget.exe" -ErrorAction SilentlyContinue
    if (!$Winget) {
        throw "Windows Package Manager (winget) is required for automatic setup. Install CMake and Visual Studio 2022 Build Tools with the Desktop development with C++ workload, then run this builder again."
    }

    if (!(Get-Command cmake.exe -ErrorAction SilentlyContinue)) {
        Write-Host "Installing CMake..." -ForegroundColor Cyan
        & $Winget.Source install --id Kitware.CMake --exact --silent `
            --accept-package-agreements --accept-source-agreements --disable-interactivity
        if ($LASTEXITCODE -ne 0) { throw "CMake installation failed with exit code $LASTEXITCODE." }
        Refresh-ProcessPath
    }

    if (!(Test-MsvcBuildTools)) {
        Write-Host "Installing Microsoft C++ Build Tools. This is a large one-time download..." -ForegroundColor Cyan
        & $Winget.Source install --id Microsoft.VisualStudio.2022.BuildTools --exact `
            --accept-package-agreements --accept-source-agreements `
            --override "--wait --passive --norestart --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"
        if ($LASTEXITCODE -ne 0) { throw "Microsoft C++ Build Tools installation failed with exit code $LASTEXITCODE." }
    }
}

function Find-AdlxRoot([string]$Base) {
    if (!(Test-Path -LiteralPath $Base)) { return $null }
    $match = Get-ChildItem -LiteralPath $Base -Directory -Recurse -ErrorAction SilentlyContinue |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName "SDK\Include\ADLX.h") } |
        Select-Object -First 1
    if ($match) { return $match.FullName }
    if (Test-Path -LiteralPath (Join-Path $Base "SDK\Include\ADLX.h")) { return $Base }
    return $null
}

$AdlxRoot = Find-AdlxRoot $AdlxCache

if ($InstallPrerequisites) {
    Install-NativeBuildPrerequisites
    Refresh-ProcessPath
}

if ($ForceDownload -or !$AdlxRoot) {
    New-Item -ItemType Directory -Path $CacheRoot -Force | Out-Null
    if (Test-Path -LiteralPath $AdlxCache) { Remove-Item -LiteralPath $AdlxCache -Recurse -Force }
    New-Item -ItemType Directory -Path $AdlxCache -Force | Out-Null

    $Zip = Join-Path $env:TEMP "OrbitTune-ADLX-$AdlxVersion.zip"
    $Uri = "https://github.com/GPUOpen-LibrariesAndSDKs/ADLX/archive/refs/tags/$AdlxVersion.zip"
    Write-Host "Downloading AMD ADLX SDK $AdlxVersion from GPUOpen..." -ForegroundColor Cyan
    Invoke-WebRequest -Uri $Uri -OutFile $Zip -UseBasicParsing
    try {
        Expand-Archive -LiteralPath $Zip -DestinationPath $AdlxCache -Force
    }
    finally {
        Remove-Item -LiteralPath $Zip -Force -ErrorAction SilentlyContinue
    }
    $AdlxRoot = Find-AdlxRoot $AdlxCache
}

if (!$AdlxRoot) { throw "AMD ADLX SDK could not be located after download." }
if (!(Get-Command cmake.exe -ErrorAction SilentlyContinue)) {
    throw "CMake is required. Run BUILD-AMD-BRIDGE.bat for automatic setup."
}
if (!(Test-MsvcBuildTools)) {
    throw "Microsoft Visual Studio 2022 C++ Build Tools are required. Run BUILD-AMD-BRIDGE.bat for automatic setup."
}

New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
if (Test-Path -LiteralPath $BuildDir) { Remove-Item -LiteralPath $BuildDir -Recurse -Force }

Write-Host "Configuring Orbit Tune AMD ADLX bridge..." -ForegroundColor Cyan
& cmake.exe -S $PSScriptRoot -B $BuildDir -A x64 "-DADLX_ROOT=$AdlxRoot"
if ($LASTEXITCODE -ne 0) { throw "CMake configuration for the AMD bridge failed with exit code $LASTEXITCODE." }

Write-Host "Building Orbit Tune AMD ADLX bridge..." -ForegroundColor Cyan
& cmake.exe --build $BuildDir --config Release
if ($LASTEXITCODE -ne 0) { throw "AMD bridge compilation failed with exit code $LASTEXITCODE." }

$BuiltExe = Join-Path $BuildDir "bin\OrbitTune.AmdBridge.exe"
if (!(Test-Path -LiteralPath $BuiltExe)) { throw "AMD bridge compilation completed but OrbitTune.AmdBridge.exe was not found." }
Copy-Item -LiteralPath $BuiltExe -Destination $OutputExe -Force

# Keep already-built development copies in sync as well. Visual Studio/.NET
# output folders contain their own Modules directory, so Orbit can legitimately
# run from there instead of the source root.
$AppBin = Join-Path $Root 'Gui\SlxdeOptimizer.App\bin'
if (Test-Path -LiteralPath $AppBin) {
    Get-ChildItem -LiteralPath $AppBin -Filter 'OrbitTune.exe' -File -Recurse -ErrorAction SilentlyContinue |
        ForEach-Object {
            $DevAmdDir = Join-Path $_.Directory.FullName 'Tools\AMD'
            New-Item -ItemType Directory -Path $DevAmdDir -Force | Out-Null
            Copy-Item -LiteralPath $OutputExe -Destination (Join-Path $DevAmdDir 'OrbitTune.AmdBridge.exe') -Force
        }
}

$License = Join-Path $AdlxRoot 'ADLX SDK License Agreement.pdf'
if (Test-Path -LiteralPath $License) {
    Copy-Item -LiteralPath $License -Destination (Join-Path $OutputDir 'ADLX SDK License Agreement.pdf') -Force
}

Write-Host "AMD ADLX bridge ready: $OutputExe" -ForegroundColor Green
