# NVIDIA Control Panel optimisation, against a pretend NVIDIA driver. No real driver is touched.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$temp = Join-Path ([IO.Path]::GetTempPath()) ('orbit-nv-' + [guid]::NewGuid().ToString('N'))
$env:ProgramData = $temp
New-Item -ItemType Directory $temp | Out-Null
foreach ($f in 'Core', 'GuiBridge') { . (Join-Path $root "Modules\$f.ps1") }
function Write-Log { }
function Check($Condition, $Message) { if (!$Condition) { throw $Message } }
function Get-CimInstance { [CmdletBinding()] param([Parameter(Position = 0)]$ClassName) if ($ClassName -eq 'Win32_VideoController') { [pscustomobject]@{ Name = 'Intel(R) UHD Graphics' }; [pscustomobject]@{ Name = $script:card } } }
function Test-IsLaptop { $script:laptop }
function Initialize-SlxdeNvidiaProfileInspector { $temp }

# The pretend driver: like NVIDIA's, it leaves values equal to its own defaults out of an export.
$defaults = @{ '1675263' = '1'; '277041154' = '0'; '3066610' = '0' }
function Invoke-SlxdeNvidiaProfileInspector {
    param($WorkDir, $Arguments)
    if ($Arguments -eq '-exportCustomized') {
        $xml = '<?xml version="1.0" encoding="utf-16"?><ArrayOfProfile>'
        foreach ($name in $script:driver.Keys) {
            $set = $script:driver[$name]; $keys = @($set.Keys | Where-Object { $defaults[$_] -ne $set[$_] })
            if ($keys.Count) { $xml += "<Profile><ProfileName>$name</ProfileName><Executeables /><Settings>" + (($keys | ForEach-Object { "<ProfileSetting><SettingNameInfo>x</SettingNameInfo><SettingID>$_</SettingID><SettingValue>$($set[$_])</SettingValue><ValueType>Dword</ValueType></ProfileSetting>" }) -join '') + '</Settings></Profile>' }
        }
        [IO.File]::WriteAllText((Join-Path $WorkDir 'CustomProfiles_test.nip'), "$xml</ArrayOfProfile>", [Text.Encoding]::Unicode)
        return
    }
    Check ($Arguments -match '^-silentImport -(merge|replace)Import "(.+)"$') "Unknown call: $Arguments"
    $mode = $Matches[1]; [xml]$x = Get-Content -LiteralPath $Matches[2] -Raw
    foreach ($p in @($x.ArrayOfProfile.Profile)) {
        $name = [string]$p.ProfileName
        if ($mode -eq 'replace') { $script:driver[$name] = @{} }
        foreach ($s in @($p.SelectNodes('Settings/ProfileSetting'))) { if ([string]$s.SettingID -ne $script:refuse) { $script:driver[$name][[string]$s.SettingID] = [string]$s.SettingValue } }
    }
}
function Show-Driver { (@($script:driver.Keys | Sort-Object | ForEach-Object { $n = $_; foreach ($k in $script:driver[$n].Keys | Sort-Object) { if ($defaults[$k] -ne $script:driver[$n][$k]) { "$n/$k=$($script:driver[$n][$k])" } } }) -join '; ') }
function Profile-Switch([bool]$On) { $r = Set-GuiNvidiaGamingProfileState -Enabled $On | ConvertFrom-Json; Check $r.success "Profile $On failed: $($r.message)"; Check ($r.profileEnabled -eq $On) "Profile shows $($r.profileEnabled) after $On"; $r }
$managed = Join-Path $temp 'Orbit Tune\ManagedStates\Nvidia'

try {
    foreach ($case in @(
        @{ Name = 'untouched driver'; Base = @{} },
        @{ Name = 'customised driver'; Base = @{ '274197361' = '5'; '277041154' = '60'; '3066610' = '1'; '11041231' = '1199655232'; '999' = '3' } })) {
        foreach ($isLaptop in $false, $true) {
            $where = "$($case.Name), laptop=$isLaptop"
            $script:card = 'NVIDIA GeForce RTX 4070'; $script:laptop = $isLaptop; $script:refuse = ''
            $script:driver = @{ 'Base Profile' = $case.Base.Clone(); 'My Game' = @{ '5' = '1' } }
            $before = Show-Driver
            $r = Profile-Switch $true
            Check (@($r.items).Count -eq 9) "${where}: controls missing"
            $base = $script:driver['Base Profile']
            foreach ($want in @{ '6600001' = '1'; '13510289' = '20'; '1675263' = '1'; '11306135' = '4294967295'; '277041154' = '0'; '15151633' = '1'; '3066610' = '0' }.GetEnumerator()) { Check ($base[$want.Key] -eq $want.Value) "${where}: $($want.Key) is $($base[$want.Key])" }
            Check ($base['274197361'] -eq $(if ($isLaptop) { $case.Base['274197361'] } else { '1' })) "${where}: wrong power mode"
            Check ($base['11041231'] -eq $case.Base['11041231']) "${where}: V-Sync was changed by the profile"
            $on = Show-Driver; [void](Profile-Switch $true); Check ($on -eq (Show-Driver)) "${where}: different when applied twice"
            [void](Profile-Switch $false)
            Check ($before -eq (Show-Driver)) "${where}: not put back. Was [$before], now [$(Show-Driver)]"
            Check (@(Get-ChildItem $managed).Count -eq 0) "${where}: files left behind"
        }
    }
    'PASS profile on, on again and off: desktop and laptop, untouched and customised driver'

    # One control switched by hand stays on when the profile is switched off; later changes by the user survive.
    $script:laptop = $false; $script:driver = @{ 'Base Profile' = @{ '999' = '3' }; 'My Game' = @{ '5' = '1' } }
    $r = Set-GuiNvidiaControlState -Setting 'refresh-rate' -Enabled $true | ConvertFrom-Json; Check $r.success $r.message
    [void](Profile-Switch $true)
    $script:driver['My Game']['5'] = '2'; $script:driver['Base Profile']['999'] = '4'
    [void](Profile-Switch $false)
    Check ((Show-Driver) -eq 'Base Profile/6600001=1; Base Profile/999=4; My Game/5=2') "User changes lost: $(Show-Driver)"
    Check ((Restore-OrbitNvidiaAll) -like 'Success*') 'Restore all failed'
    Check ((Show-Driver) -eq 'Base Profile/999=4; My Game/5=2') "Restore all: $(Show-Driver)"
    Check ((Restore-OrbitNvidiaAll) -like 'Skipped*') 'Restore all ran twice'

    # Every individual control, on and off.
    foreach ($d in Get-OrbitNvidiaControlDefinitions) {
        $before = Show-Driver
        foreach ($on in $true, $false) {
            $r = Set-GuiNvidiaControlState -Setting $d.id -Enabled $on | ConvertFrom-Json
            Check ($r.success -and ($r.items | Where-Object id -eq $d.id).managed -eq $on) "$($d.id) $on : $($r.message)"
        }
        Check ($before -eq (Show-Driver)) "$($d.id) was not put back"
    }
    'PASS individual controls, restore all, and changes made by the user since'

    # A driver that refuses a value: everything goes back and the page keeps its controls.
    $before = Show-Driver; $script:refuse = '13510289'
    $r = Set-GuiNvidiaGamingProfileState -Enabled $true | ConvertFrom-Json
    Check (!$r.success -and $r.available -and @($r.items).Count -eq 9 -and !$r.profileEnabled) 'Refused value was not reported properly'
    Check ($before -eq (Show-Driver)) "Refused value left changes: $(Show-Driver)"
    Check ((Apply-GuiNvidiaControlPanelOptimisation) -like 'Failed:*') 'Failure was reported as success'
    $script:refuse = ''; $script:card = 'AMD Radeon RX 9070 XT'
    $r = Set-GuiNvidiaGamingProfileState -Enabled $true | ConvertFrom-Json
    Check (!$r.success -and !$r.available) 'No NVIDIA card was not reported'
    'PASS refused value rolls back; no NVIDIA card is reported'
}
finally { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
