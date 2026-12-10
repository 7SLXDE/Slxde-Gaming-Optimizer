$ErrorActionPreference = 'Stop'

function Write-Log { param([string]$Message) }

. (Join-Path $PSScriptRoot '..\Modules\GameConfigs.ps1')

$TestRoot = Join-Path ([IO.Path]::GetTempPath()) ("orbit-game-config-tests-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $TestRoot -Force | Out-Null

$OldUserProfile = $env:USERPROFILE
$OldLocalAppData = $env:LOCALAPPDATA
$OldProgramData = $env:ProgramData

try {
    $env:USERPROFILE = $TestRoot
    $env:LOCALAPPDATA = $TestRoot
    $env:ProgramData = $TestRoot
    function Get-OrbitDocumentsPath { return (Join-Path $env:USERPROFILE 'Documents') }

    $FortnitePath = Join-Path $TestRoot 'FortniteGame\Saved\Config\WindowsClient\GameUserSettings.ini'
    New-Item -ItemType Directory -Path (Split-Path $FortnitePath -Parent) -Force | Out-Null
    @'
[/Script/FortniteGame.FortGameUserSettings]
FrameRateLimit=165.000000
ResolutionSizeX=2560
ResolutionSizeY=1440

[ScalabilityGroups]
sg.ShadowQuality=3
sg.EffectsQuality=3
UnknownOrbitTest=KeepMe
'@ | ForEach-Object { [IO.File]::WriteAllText($FortnitePath, $_, (New-Object System.Text.UTF8Encoding $false)) }

    $FortniteResult = Apply-GuiFortniteConfig
    $FortniteText = (Get-Content -LiteralPath $FortnitePath -Raw) -replace "`r`n","`n"
    if ($FortniteResult -match '^Failed:') { throw $FortniteResult }
    if ($FortniteText -notmatch '(?m)^FrameRateLimit=0\.000000$') { throw 'Fortnite gameplay cap was not removed.' }
    if ($FortniteText -notmatch '(?m)^ResolutionSizeX=2560$' -or $FortniteText -notmatch '(?m)^ResolutionSizeY=1440$') { throw 'Fortnite resolution was changed.' }
    if ($FortniteText -notmatch '(?m)^sg\.ShadowQuality=0$' -or $FortniteText -notmatch '(?m)^sg\.EffectsQuality=0$') { throw 'Fortnite recognised scalability values were not reduced.' }
    if ($FortniteText -notmatch '(?m)^UnknownOrbitTest=KeepMe$') { throw 'Fortnite unknown setting was changed.' }
    if ($FortniteText -match '(?m)^sg\.TextureQuality=') { throw 'Fortnite missing setting was invented.' }

    Write-Output 'GAME_CONFIG_FIXTURES_OK'
}
finally {
    $env:USERPROFILE = $OldUserProfile
    $env:LOCALAPPDATA = $OldLocalAppData
    $env:ProgramData = $OldProgramData
    Remove-Item -LiteralPath $TestRoot -Recurse -Force -ErrorAction SilentlyContinue
}
