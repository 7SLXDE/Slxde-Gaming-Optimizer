# Startup matcher: wildcard names, exact backup and restore. Uses a throwaway HKCU key only.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../Modules/AppOptimizer.ps1')
$env:ProgramData = Join-Path ([IO.Path]::GetTempPath()) ('orbit-app-' + [guid]::NewGuid().ToString('N'))
$Run = 'HKCU:\Software\OrbitTuneTest-' + [guid]::NewGuid().ToString('N')
$script:OrbitRunKeys = @($Run)
function Check($c, $m) { if (!$c) { throw $m } }
try {
    New-Item -Path $Run -Force | Out-Null
    New-ItemProperty -Path $Run -Name 'Mozilla-Firefox-308046B0AF4A39CB' -Value '"C:\Program Files\Mozilla Firefox\firefox.exe" -os-autostart' -PropertyType String | Out-Null
    New-ItemProperty -Path $Run -Name 'KeepMe' -Value 'x' -PropertyType String | Out-Null
    $r = Optimize-GuiFirefox
    Check ($r -like 'Disabled 1 Firefox startup entry*') "Firefox not found: $r"
    Check (!((Get-Item $Run).GetValueNames() -contains 'Mozilla-Firefox-308046B0AF4A39CB')) 'Firefox entry still present'
    Check ((Get-Item $Run).GetValueNames() -contains 'KeepMe') 'Unrelated entry removed'
    $r = Optimize-GuiSteam
    Check ($r -like 'No Steam startup entry was found*') "Steam false success: $r"
    $r = Restore-GuiFirefox
    Check ((Get-ItemProperty $Run).'Mozilla-Firefox-308046B0AF4A39CB' -like '*-os-autostart') 'Firefox value not restored exactly'
    Write-Output 'APP_STARTUP_OK'
}
finally {
    Remove-Item -Path $Run -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -Path $env:ProgramData -Recurse -Force -ErrorAction SilentlyContinue
}

# Policy profiles: a setting added in a newer build is backed up into an existing backup file.
$env:ProgramData = Join-Path ([IO.Path]::GetTempPath()) ('orbit-pol-' + [guid]::NewGuid().ToString('N'))
$Pol = 'HKCU:\Software\OrbitTuneTest-' + [guid]::NewGuid().ToString('N')
try {
    New-Item -Path $Pol -Force | Out-Null
    New-ItemProperty -Path $Pol -Name 'B' -Value 7 -PropertyType DWord | Out-Null
    Set-OrbitReversiblePolicies 't' @(@{ Path=$Pol; Name='A'; Value=0 })
    Set-OrbitReversiblePolicies 't' @(@{ Path=$Pol; Name='A'; Value=0 }, @{ Path=$Pol; Name='B'; Value=0 })
    [void](Restore-OrbitReversiblePolicies 't')
    $k = Get-Item $Pol
    if (@($k.GetValueNames()) -contains 'A') { throw 'Policy A not removed on restore' }
    if ($k.GetValue('B') -ne 7) { throw 'Policy B added later was not restored to 7' }
    Write-Output 'APP_POLICY_MERGE_OK'
}
finally {
    Remove-Item -Path $Pol -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -Path $env:ProgramData -Recurse -Force -ErrorAction SilentlyContinue
}
