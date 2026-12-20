# Turns every switch in the app on, on again, and off, using the real module code.
#   powershell -NoProfile -ExecutionPolicy Bypass -File Tests\Toggles.Tests.ps1
# This PC is never changed: HKLM and HKCU are redirected to a throwaway key for this process,
# backups go to a temp folder, and services, power plans, network adapters and so on are stand-ins.
# What each switch changes is compared with Tests\Toggles.expected.txt. After a deliberate change,
# run with -Update and read the difference.
param([switch]$Update, [string]$Only)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$failures = New-Object System.Collections.Generic.List[string]

# ---- which switches exist
$js = [IO.File]::ReadAllText((Join-Path $root 'Gui\SlxdeOptimizer.App\Web\app.js'))
$cs = [IO.File]::ReadAllText((Join-Path $root 'Gui\SlxdeOptimizer.App\WebMainWindow.xaml.cs'))
$str = "'((?:[^'\\]|\\.)*)'"
$switches = [ordered]@{}
foreach ($m in [regex]::Matches($js, "card\($(@($str) * 7 -join ',\s*')\)")) {
    if ($m.Groups[6].Value -eq 'toggle') { $switches[$m.Groups[3].Value] = @{ Title = $m.Groups[1].Value -replace '\\', ''; On = $m.Groups[3].Value; Off = $m.Groups[7].Value } }
}
if ($switches.Count -lt 50) { throw "Only $($switches.Count) switches were found in app.js." }

# App profiles are listed as a map instead of as cards.
foreach ($m in [regex]::Matches($js, "'(Optimize-Gui(\w+))':'(Restore-Gui\2)'")) {
    if (!$switches.Contains($m.Groups[1].Value)) { $switches[$m.Groups[1].Value] = @{ Title = "App: $($m.Groups[2].Value)"; On = $m.Groups[1].Value; Off = $m.Groups[3].Value } }
}

# ---- wiring: page -> state key -> allow-list -> module function
$functions = @{}
foreach ($file in Get-ChildItem (Join-Path $root 'Modules\*.ps1')) {
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
    foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) { $functions[$f.Name] = $f }
}
foreach ($s in $switches.Values) {
    $key = [regex]::Match($js, "'$($s.On)':'(\w+)'").Groups[1].Value
    if (!$key) { $failures.Add("$($s.Title): the page has no state key") }
    if ($cs -notmatch "\[`"$($s.On)`"\] = `"$key`"") { $failures.Add("$($s.Title): the app does not remember it as on") }
    if ($s.Off -ne 'Restore-GuiPowerPlanSelection' -and $cs -notmatch "\[`"$($s.Off)`"\] = `"$key`"") { $failures.Add("$($s.Title): the app does not remember it as off") }
    foreach ($name in $s.On, $s.Off) { if (!$functions[$name]) { $failures.Add("$($s.Title): $name does not exist") } }
}

# The same rules the app uses to decide whether an action worked.
function Test-Worked([string]$Text) {
    $v = $Text.Trim()
    return !($v.Length -eq 0 -or $v -match '^(ERROR:|Failed|No |Close )' -or $v -match 'not found|could not|try again|Nothing was changed|no recognised')
}

# ---- everything the switches call that is not Orbit code must have a stand-in below
$harmless = 'ForEach-Object','Where-Object','Select-Object','Sort-Object','Get-Content','Set-Content','Add-Content','ConvertTo-Json','ConvertFrom-Json','Join-Path','Split-Path','Test-Path','Out-Null','New-Object','Remove-Item','New-Item','Get-Item','Get-ItemProperty','New-ItemProperty','Set-ItemProperty','Remove-ItemProperty','Out-String','Get-ChildItem','Copy-Item','Move-Item','Get-Date','Get-Command','Add-Type','Add-Member','Write-Host','Measure-Object','Select-String'
function Get-OutsideCommands([string]$Name, $Seen, $Found) {
    if ($Seen[$Name]) { return }
    $Seen[$Name] = $true
    foreach ($c in $functions[$Name].Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
        $command = $c.GetCommandName()
        if (!$command) { continue }
        if ($functions[$command]) { Get-OutsideCommands $command $Seen $Found } elseif ($command -notin $harmless) { $Found[$command] = $Name }
    }
}

$id = 'OrbitTuneTest-' + [guid]::NewGuid().ToString('N')
$temp = Join-Path $env:TEMP $id
New-Item -ItemType Directory -Path $temp | Out-Null
$env:ProgramData = Join-Path $temp 'ProgramData'; $env:LOCALAPPDATA = Join-Path $temp 'Local'; $env:APPDATA = Join-Path $temp 'Roaming'
foreach ($d in $env:ProgramData, $env:LOCALAPPDATA, $env:APPDATA) { New-Item -ItemType Directory -Path $d | Out-Null }
foreach ($file in Get-ChildItem (Join-Path $root 'Modules\*.ps1')) { . $file.FullName }

Add-Type -TypeDefinition 'using System;using System.Runtime.InteropServices;public static class OrbitTestRegistry{[DllImport("advapi32.dll")]public static extern int RegOverridePredefKey(IntPtr key,IntPtr target);}'
Add-Type -AssemblyName System.ServiceProcess

# ---- stand-ins
function Assert-Admin { $true }
function Write-Log { param($Message, $Level) }
function Write-Host { }
function Update-OrbitLiveSetting { param([string]$Name) if ($script:OrbitLiveSettings -contains $Name) { $script:live += $Name } }

$alias = @{ SUB_USB = '2a737441-1930-4402-8d77-b2bebba308a3'; USBSELECTIVE = '48e6b7a6-50f5-4782-a5d4-53bb8f07e226'; SUB_PCIEXPRESS = '501a4d13-42af-4429-9fd1-a8218c268e20'; ASPM = 'ee12f906-d277-404b-b6da-e5fa1a576df5'; SUB_PROCESSOR = '54533251-82be-4824-96c1-47b60b740d00'; PERFBOOSTMODE = 'be337238-0d82-4146-a960-4f3749d470c7' }
$balanced = '381b4222-f694-41f0-9685-ff5bb260df2e'; $custom = '11111111-2222-3333-4444-555555555555'; $high = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
function Resolve-Scheme($s) { if ($s -eq 'SCHEME_CURRENT') { $script:active } elseif ($s -eq 'SCHEME_BALANCED') { $balanced } elseif ($s -eq 'SCHEME_MIN') { $high } else { $s } }
function Resolve-Setting($s) { if ($alias[$s]) { $alias[$s] } else { $s } }
function powercfg {
    $a = @($args | ForEach-Object { $_ }); $verb = ([string]$a[0]) -replace '^[-/]', ''
    $global:LASTEXITCODE = 0
    switch ($verb) {
        'list' { foreach ($p in $script:plans.Keys) { "Power Scheme GUID: $p  ($($script:plans[$p]))" + $(if ($p -eq $script:active) { ' *' }) } }
        'getactivescheme' { "Power Scheme GUID: $($script:active)  ($($script:plans[$script:active]))" }
        { $_ -in 'setactive', 's' } { $p = Resolve-Scheme $a[1]; if ($script:plans.Contains($p)) { $script:active = $p } else { $global:LASTEXITCODE = 1 } }
        'duplicatescheme' { $new = '99999999-8888-7777-6666-555555555555'; $script:plans[$new] = 'copy'; foreach ($k in @($script:power.Keys)) { if ($k -like "$(Resolve-Scheme $a[1])|*") { $script:power[$k.Replace($high, $new)] = $script:power[$k] } }; "Power Scheme GUID: $new  (copy)" }
        'changename' { $script:plans[$a[1]] = $a[2] }
        { $_ -in 'setacvalueindex', 'setdcvalueindex' } {
            $k = "$(Resolve-Scheme $a[1])|$(Resolve-Setting $a[2])|$(Resolve-Setting $a[3])|$($verb.Substring(3, 2).ToUpper())"
            if ($script:power.Contains($k)) { $script:power[$k] = [int64]$a[4] } else { $global:LASTEXITCODE = 1 }
        }
        'qh' { foreach ($src in 'AC', 'DC') { 'Current {0} Power Setting Index: 0x{1:x8}' -f $src, $script:power["$(Resolve-Scheme $a[1])|$(Resolve-Setting $a[2])|$(Resolve-Setting $a[3])|$src"] } }
        default { throw "powercfg stand-in: unknown $verb" }
    }
}
function cmd { $line = $args[-1] -replace '\s*>nul.*$', ''; $p = -split $line; if ($p[0] -ne 'powercfg') { throw "cmd stand-in: $line" }; powercfg @($p[1..($p.Count - 1)]) }
function Get-OrbitPowerSetting { param($Scheme, $SubGroup, $Setting, $Source = 'AC') $v = $script:power["$Scheme|$SubGroup|$Setting|$Source"]; if ($null -ne $v) { [int64]$v } }

function Get-Service { [CmdletBinding()] param($Name) $s = $script:services[$Name]; if (!$s) { if ($ErrorActionPreference -eq 'Stop') { throw "no service $Name" }; return }
    [pscustomobject]@{ Name = $Name; Status = [System.ServiceProcess.ServiceControllerStatus]$s.Status; StartType = $s.Start; DependentServices = @($script:services.Keys | Where-Object { $script:services[$_].Needs -eq $Name } | ForEach-Object { [pscustomobject]@{ Name = $_; Status = [System.ServiceProcess.ServiceControllerStatus]$script:services[$_].Status } }) } }
function Stop-Service { [CmdletBinding()] param($Name, [switch]$Force)
    $needs = @($script:services.Keys | Where-Object { $script:services[$_].Needs -eq $Name -and $script:services[$_].Status -eq 'Running' })
    if ($needs -and !$Force) { if ($ErrorActionPreference -eq 'Stop') { throw "Cannot stop service '$Name' because it has dependent services." }; return }
    foreach ($n in @($needs) + $Name) { $script:services[$n].Status = 'Stopped' } }
function Start-Service { [CmdletBinding()] param($Name) if ($script:services[$Name].Start -eq 4) { throw "$Name is disabled" }; $script:services[$Name].Status = 'Running' }
function Set-ServiceStart($Name, $Value) { $script:services[$Name].Start = $Value; New-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\$Name" -Name Start -Value $Value -PropertyType DWord -Force | Out-Null }
function Set-Service { [CmdletBinding()] param($Name, $StartupType) Set-ServiceStart $Name (@{ Automatic = 2; Manual = 3; Disabled = 4 }[[string]$StartupType]) }
function sc.exe { $global:LASTEXITCODE = 0; if ($args[0] -ne 'config') { throw 'sc stand-in' }; Set-ServiceStart $args[1] (@{ auto = 2; 'delayed-auto' = 2; demand = 3; disabled = 4 }[[string]$args[3]]) }

function Get-Process { [CmdletBinding()] param([Parameter(Position = 0)][string[]]$Name, $Id) $script:procs | Where-Object { if ($Id) { $_.Id -eq $Id } else { $_.ProcessName -in $Name } } }
function Stop-Process { [CmdletBinding()] param($Id, [switch]$Force) $script:procs = @($script:procs | Where-Object { $_.Id -ne $Id }) }

function Get-CimInstance { [CmdletBinding()] param($ClassName, $Namespace, $Filter)
    switch ($ClassName) {
        'Win32_VideoController' { [pscustomobject]@{ Name = 'AMD Radeon RX 9070 XT'; PNPDeviceID = 'PCI\VEN_1002&DEV_7550\6&1'; AdapterRAM = 4293918720 } }
        'MSPower_DeviceEnable' { $script:usb }
        'Win32_SystemEnclosure' { [pscustomobject]@{ ChassisTypes = @(3) } }
        'Win32_Battery' { }
        'Win32_ComputerSystem' { [pscustomobject]@{ PCSystemType = 1; PCSystemTypeEx = 1 } }
        default { throw "CIM stand-in: $ClassName" }
    } }
function Set-CimInstance { [CmdletBinding()] param($InputObject) ($script:usb | Where-Object InstanceName -eq $InputObject.InstanceName).Enable = $InputObject.Enable }

$guid = '{AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE}'
function Get-NetRoute { [CmdletBinding()] param($DestinationPrefix, $AddressFamily) [pscustomobject]@{ State = 'Alive'; InterfaceIndex = 5; RouteMetric = 0; InterfaceMetric = 25 } }
function Get-NetIPInterface { [CmdletBinding()] param($InterfaceIndex, $AddressFamily) [pscustomobject]@{ InterfaceMetric = 25 } }
function Get-NetIPConfiguration { [CmdletBinding()] param() }
function Get-NetAdapter { [CmdletBinding()] param($InterfaceIndex, $Name, [switch]$Physical) [pscustomobject]@{ Name = $script:nic; InterfaceDescription = "$($script:nic) adapter"; Status = 'Up'; HardwareInterface = $true; InterfaceGuid = $guid; ifIndex = 5; LinkSpeed = '1 Gbps'; MediaType = ''; PhysicalMediaType = '' } }
function Get-NetAdapterAdvancedProperty { [CmdletBinding()] param($Name, $DisplayName) foreach ($k in $script:props.Keys) { $p = $script:props[$k]; [pscustomobject]@{ Name = $Name; DisplayName = $k; DisplayValue = $p.Value; RegistryKeyword = ''; RegistryValue = @([string][array]::IndexOf($p.Valid, $p.Value)); ValidDisplayValues = $p.Valid } } }
function Set-NetAdapterAdvancedProperty { [CmdletBinding()] param($Name, $DisplayName, $DisplayValue, $RegistryValue, [switch]$NoRestart)
    $p = $script:props[$DisplayName]; if (!$DisplayValue) { $DisplayValue = $p.Valid[[int]$RegistryValue[0]] }
    if ($DisplayValue -notin $p.Valid) { throw "driver rejects $DisplayValue" }; $p.Value = $DisplayValue }
function Get-NetAdapterPowerManagement { [CmdletBinding()] param($Name) $copy = New-Object psobject; foreach ($k in $script:nicPower.Keys) { $copy | Add-Member $k $script:nicPower[$k] }; $copy }
function Disable-NetAdapterPowerManagement { [CmdletBinding()] param($Name, [switch]$NoRestart) foreach ($k in @($script:nicPower.Keys)) { $script:nicPower[$k] = 'Disabled' } }
function Set-NetAdapterPowerManagement { [CmdletBinding()] param([Parameter(ValueFromPipeline)]$InputObject, [switch]$NoRestart) process { foreach ($k in @($script:nicPower.Keys)) { $script:nicPower[$k] = $InputObject.$k } } }
function Get-NetAdapterRss { [CmdletBinding()] param($Name) [pscustomobject]@{ Enabled = $script:net.Rss } }
function Enable-NetAdapterRss { [CmdletBinding()] param($Name) $script:net.Rss = $true }
function Disable-NetAdapterRss { [CmdletBinding()] param($Name) $script:net.Rss = $false }
function Get-NetAdapterRsc { [CmdletBinding()] param($Name) [pscustomobject]@{ IPv4Enabled = $script:net.Rsc4; IPv6Enabled = $script:net.Rsc6 } }
function Set-Rsc($On, $v4, $v6) { if ($v4 -or !$v6) { $script:net.Rsc4 = $On }; if ($v6 -or !$v4) { $script:net.Rsc6 = $On } }
function Enable-NetAdapterRsc { [CmdletBinding()] param($Name, [switch]$IPv4, [switch]$IPv6) Set-Rsc $true $IPv4 $IPv6 }
function Disable-NetAdapterRsc { [CmdletBinding()] param($Name, [switch]$IPv4, [switch]$IPv6) Set-Rsc $false $IPv4 $IPv6 }
function Get-NetTCPSetting { [CmdletBinding()] param($SettingName) [pscustomobject]@{ AutoTuningLevelLocal = $script:net.Window } }
function netsh {
    $line = $args -join ' '; $global:LASTEXITCODE = 0
    if ($line -eq 'int udp show global') { "Receive Offload State               : $($script:net.Uro)" }
    elseif ($line -match '^int udp set global uro=(enabled|disabled)$') { $script:net.Uro = $Matches[1] }
    elseif ($line -match '^int tcp set global autotuninglevel=(disabled|highlyrestricted|restricted|normal|experimental)$') { $script:net.Window = $Matches[1] }
    else { throw "netsh stand-in: $line" } }
function ipconfig { }
function Restart-Service { [CmdletBinding()] param($Name, [switch]$Force) $script:audioRestarts++ }
function Clear-DnsClientCache { [CmdletBinding()] param() }
function Resolve-DnsName { [CmdletBinding()] param($Name, $Type, $Server, [switch]$DnsOnly, [switch]$NoHostsFile, [switch]$QuickTimeout) if ($Server -ne '1.1.1.1') { Start-Sleep -Milliseconds 25 }; 'ok' }
function Get-DnsClientServerAddress { [CmdletBinding()] param($InterfaceIndex, $AddressFamily) [pscustomobject]@{ ServerAddresses = @($script:net.Dns) } }
function Set-DnsClientServerAddress { [CmdletBinding()] param($InterfaceIndex, $ServerAddresses, [switch]$ResetServerAddresses) $script:net.Dns = if ($ResetServerAddresses) { @('192.168.1.1') } else { @($ServerAddresses) } }

$outside = @{}
foreach ($s in $switches.Values) { $seen = @{}; foreach ($n in $s.On, $s.Off) { if ($functions[$n]) { Get-OutsideCommands $n $seen $outside } } }
foreach ($c in $outside.Keys) { if ((Get-Command $c -ErrorAction SilentlyContinue).CommandType -ne 'Function') { throw "$($outside[$c]) runs '$c', which has no stand-in. Add one before testing, or it would run for real." } }

# ---- a fresh pretend PC for every run
function Reset-Pc {
    foreach ($hive in 'HKLM:\', 'HKCU:\') { Get-ChildItem $hive | Remove-Item -Recurse -Force }
    foreach ($d in $env:ProgramData, $env:LOCALAPPDATA, $env:APPDATA) { Get-ChildItem $d -Force | Remove-Item -Recurse -Force }
    $script:live = @()
    $script:plans = [ordered]@{ $balanced = 'Balanced'; $custom = 'My plan' }; $script:active = $custom; $script:power = [ordered]@{}
    foreach ($p in $balanced, $custom, $high) {
        foreach ($src in 'AC', 'DC') {
            $script:power["$p|$($alias.SUB_USB)|$($alias.USBSELECTIVE)|$src"] = 1
            $script:power["$p|$($alias.SUB_PCIEXPRESS)|$($alias.ASPM)|$src"] = 2
            $script:power["$p|$($alias.SUB_PROCESSOR)|$($alias.PERFBOOSTMODE)|$src"] = 1
            $script:power["$p|0012ee47-9041-4b5d-9b77-535fba8b1442|6738e2c4-e8a5-4a42-b16a-e040e769756e|$src"] = 1200
            $script:power["$p|0012ee47-9041-4b5d-9b77-535fba8b1442|0b2d69d7-a2a1-449c-9680-f91c70521c60|$src"] = 3
        }
    }
    $script:services = [ordered]@{ DiagTrack = @{ Status = 'Running'; Start = 2 }; bthserv = @{ Status = 'Running'; Start = 3 }; BTAGService = @{ Status = 'Running'; Start = 3 }; BluetoothUserService_1 = @{ Status = 'Running'; Start = 3; Needs = 'bthserv' }; Spooler = @{ Status = 'Running'; Start = 2 } }
    $script:usb = @([pscustomobject]@{ InstanceName = 'USB\A'; Enable = $true }, [pscustomobject]@{ InstanceName = 'HID\B'; Enable = $false }, [pscustomobject]@{ InstanceName = 'PCI\C'; Enable = $true })
    $number = 100
    $script:procs = @(foreach ($n in 'Discord', 'Spotify', 'lghub', 'RazerCentral', 'iCUE', 'SteelSeriesGG', 'Medal', 'wallpaper64', 'explorer') { [pscustomobject]@{ Id = ($number++); ProcessName = $n; StartTime = [datetime]'2026-01-01'; PriorityClass = [System.Diagnostics.ProcessPriorityClass]::Normal } })
    $obs = Join-Path $env:APPDATA 'obs-studio'; New-Item -ItemType Directory $obs | Out-Null; [IO.File]::WriteAllText("$obs\global.ini", "[General]`r`nPre19Defaults=false`r`n[Video]`r`nRenderer=Direct3D 11`r`n")
    $script:nic = 'Ethernet'
    $onOff = 'Disabled', 'Enabled'
    $script:props = [ordered]@{
        'Energy Efficient Ethernet' = @{ Value = 'Enabled'; Valid = $onOff }; 'Green Ethernet' = @{ Value = 'Enabled'; Valid = $onOff }; 'Interrupt Moderation' = @{ Value = 'Enabled'; Valid = $onOff }
        'Flow Control' = @{ Value = 'Rx & Tx Enabled'; Valid = 'Disabled', 'Rx & Tx Enabled' }; 'Wake on Magic Packet' = @{ Value = 'Enabled'; Valid = $onOff }; 'Jumbo Packet' = @{ Value = '1514'; Valid = '1514', '9014' }
        'Transmit Power' = @{ Value = '3. Medium'; Valid = '1. Lowest', '3. Medium', '5. Highest' }; 'Roaming Aggressiveness' = @{ Value = '3. Medium'; Valid = '1. Lowest', '3. Medium', '5. Highest' }
        'MIMO Power Save Mode' = @{ Value = 'Auto SMPS'; Valid = 'Auto SMPS', 'No SMPS' }; 'U-APSD support' = @{ Value = 'Enabled'; Valid = $onOff }
    }
    $script:nicPower = [ordered]@{}; foreach ($k in 'AllowComputerToTurnOffDevice', 'D0PacketCoalescing', 'DeviceSleepOnDisconnect', 'ArpOffload', 'NSOffload', 'RsnRekeyOffload', 'SelectiveSuspend', 'WakeOnMagicPacket', 'WakeOnPattern') { $script:nicPower[$k] = 'Enabled' }
    $script:nicPower.ArpOffload = 'Disabled'
    $script:net = [ordered]@{ Rss = $false; Rsc4 = $true; Rsc6 = $false; Uro = 'enabled'; Window = 'normal'; Dns = @('192.168.1.1') }
    foreach ($k in 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power', 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel', "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$guid",
        'HKCU:\Control Panel\Mouse', 'HKCU:\Control Panel\Keyboard', 'HKCU:\Control Panel\Desktop\WindowMetrics', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications\Microsoft.BingWeather_8wekyb3d8bbwe', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications\Other.App_1') { New-Item $k -Force | Out-Null }
    New-Item 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Force | Out-Null
    New-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name EditionID -Value 'Professional' -Force | Out-Null
    foreach ($n in $script:services.Keys) { New-Item "HKLM:\SYSTEM\CurrentControlSet\Services\$n" -Force | Out-Null; Set-ServiceStart $n $script:services[$n].Start }
    foreach ($v in @(@('Mouse', 'MouseSpeed', '1'), @('Mouse', 'MouseThreshold1', '6'), @('Mouse', 'MouseThreshold2', '10'), @('Mouse', 'MouseHoverTime', '400'), @('Keyboard', 'KeyboardSpeed', '20'), @('Desktop', 'MenuShowDelay', '400'), @('Desktop\WindowMetrics', 'MinAnimate', '1'))) { New-ItemProperty "HKCU:\Control Panel\$($v[0])" -Name $v[1] -Value $v[2] -Force | Out-Null }
    foreach ($v in @(@('HKLM:\Software', 'LGHUB'), @('HKLM:\Software', 'iCUE'), @('HKLM:\Software\WOW6432Node', 'Razer Synapse'), @('HKLM:\Software\WOW6432Node', 'Adobe Creative Cloud'), @('HKLM:\Software', 'SecurityHealth'))) { $k = "$($v[0])\Microsoft\Windows\CurrentVersion\Run"; if (!(Test-Path $k)) { New-Item $k -Force | Out-Null }; New-ItemProperty $k -Name $v[1] -Value "%ProgramFiles%\$($v[1]).exe" -PropertyType ExpandString -Force | Out-Null }
    foreach ($v in 'Mozilla-Firefox-308046B0AF4A39CB', 'Streamlabs Desktop', 'SteelSeriesGG', 'Spotify', 'Medal', 'WallpaperEngine', 'Steam', 'OneDrive', 'Discord') { New-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name $v -Value "`"C:\$v.exe`"" -Force | Out-Null }
    # Sound devices: a headset with Windows' effects but "Disable all enhancements" ticked, a Realtek output whose
    # driver hides the option, and an unplugged device that must be left alone.
    $render = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices\Audio\Render'
    foreach ($dev in @(@('{headset}', 1, 'Headset'), @('{realtek}', 1, 'Speakers'), @('{unplugged}', 4, 'Old speakers'))) {
        New-Item "$render\$($dev[0])\Properties" -Force | Out-Null; New-Item "$render\$($dev[0])\FxProperties" -Force | Out-Null
        New-ItemProperty "$render\$($dev[0])" -Name DeviceState -Value $dev[1] -PropertyType DWord -Force | Out-Null
        New-ItemProperty "$render\$($dev[0])\Properties" -Name '{a45c254e-df1c-4efd-8020-67d146a850e0},2' -Value $dev[2] -Force | Out-Null
    }
    $fx = '{d04e05a6-594b-4fb6-a80d-01af5eed7d1d}'
    New-ItemProperty "$render\{headset}\FxProperties" -Name "$fx,5" -Value '{C9453E73-8C5C-4463-9984-AF8BAB2F5447}' -Force | Out-Null
    New-ItemProperty "$render\{headset}\FxProperties" -Name '{1da5d803-d492-4edd-8c23-e0c0ffee7f0e},5' -Value 1 -PropertyType DWord -Force | Out-Null
    foreach ($v in @(@(13, '{DA2C9ECE-7418-4906-B4FA-0A00B3EB88AA}'), @(14, '{A296D363-EE83-4af9-9BE7-729C1296150A}'), @(15, '{A29EB043-6CE2-4ee2-B38C-F58719E0D88F}'))) { New-ItemProperty "$render\{realtek}\FxProperties" -Name "$fx,$($v[0])" -Value $v[1] -Force | Out-Null }
    New-ItemProperty "$render\{realtek}\FxProperties" -Name '{d3993a3f-99c2-4402-b5ec-a92a0367664b},5' -Value ([string[]]@('{C18E2F7E-933D-4965-B7D1-1EEF228D2AF3}')) -PropertyType MultiString -Force | Out-Null
    New-ItemProperty "$render\{unplugged}\FxProperties" -Name "$fx,13" -Value '{DA2C9ECE-7418-4906-B4FA-0A00B3EB88AA}' -Force | Out-Null
}

function Get-PcState {
    $state = [ordered]@{}
    foreach ($hive in 'HKCU:\', 'HKLM:\') {
        foreach ($key in Get-ChildItem $hive -Recurse) {
            $path = $hive + ($key.Name -replace '^HKEY_[A-Z_]+\\', '')
            foreach ($name in $key.GetValueNames()) { $state["$path|$name"] = "$($key.GetValueKind($name)):$($key.GetValue($name, $null, 'DoNotExpandEnvironmentNames') -join ',')" }
        }
    }
    foreach ($n in $script:procs) { $state["program $($n.ProcessName)"] = [string]$n.PriorityClass }
    $state['OBS global.ini'] = (Get-Content "$env:APPDATA\obs-studio\global.ini") -join ' / '
    foreach ($n in $script:services.Keys) { $state["service $n"] = $script:services[$n].Status }
    $state['power plan'] = $script:plans[$script:active]
    if ($s.On -like 'Set-*PowerPlan') { foreach ($k in 'SUB_USB|USBSELECTIVE', 'SUB_PCIEXPRESS|ASPM') { $g, $v = $k -split '\|'; $state["active plan $v"] = $script:power["$($script:active)|$($alias[$g])|$($alias[$v])|AC"] } }
    foreach ($k in $script:power.Keys) { if ($script:plans.Contains(($k -split '\|')[0]) -and $k -notlike '99999999*') { $state["power $k"] = $script:power[$k] } }
    foreach ($d in $script:usb) { $state["usb $($d.InstanceName)"] = $d.Enable }
    foreach ($k in $script:props.Keys) { $state["adapter $k"] = $script:props[$k].Value }
    foreach ($k in $script:nicPower.Keys) { $state["adapter power $k"] = $script:nicPower[$k] }
    foreach ($k in $script:net.Keys) { $state["net $k"] = $script:net[$k] -join ',' }
    return $state
}
function Compare-Pc($A, $B) { foreach ($k in @($A.Keys) + @($B.Keys | Where-Object { !$A.Contains($_) })) { $x = if ($A.Contains($k)) { $A[$k] } else { '(not set)' }; $y = if ($B.Contains($k)) { $B[$k] } else { '(not set)' }; if ([string]$x -cne [string]$y) { [pscustomobject]@{ Item = $k; From = $x; To = $y } } } }

# ---- run
$report = New-Object System.Collections.Generic.List[string]
$hklm = [IntPtr][int]0x80000002; $hkcu = [IntPtr][int]0x80000001
$base = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey("Software\$id")
$fakeLm = $base.CreateSubKey('LM'); $fakeCu = $base.CreateSubKey('CU')
try {
    # JSON support looks things up in the registry the first time it is used, so load it first.
    ConvertTo-Json ([pscustomobject]@{ A = @(1) }) | ConvertFrom-Json | Out-Null
    [void][OrbitTestRegistry]::RegOverridePredefKey($hklm, $fakeLm.Handle.DangerousGetHandle())
    [void][OrbitTestRegistry]::RegOverridePredefKey($hkcu, $fakeCu.Handle.DangerousGetHandle())
    if ((Test-Path 'HKLM:\SOFTWARE\Microsoft') -or (Test-Path 'HKCU:\Software\Microsoft')) { throw 'The registry was not redirected. Stopping before anything is changed.' }

    foreach ($s in $switches.Values) {
        if ($Only -and $s.On -notlike $Only) { continue }
        $expected = $null
        foreach ($pass in 'default settings', 'settings already changed') {
            $where = "$($s.Title) [$pass]"
            Reset-Pc
            if ($s.On -like '*Wifi*') { $script:nic = 'Wi-Fi' }
            if ($pass -ne 'default settings') {
                # The same values, but holding something else, so a restore to Windows defaults is caught.
                foreach ($c in $expected | Where-Object { $_.Item -match '^HK' -and $_.To -ne '(not set)' -and $_.Item -notmatch '\\Services\\[^\\]+\|Start$|\\Run\|' }) {
                    $path, $name = $c.Item -split '\|', 2
                    Confirm-OrbitRegKey $path
                    $old = if ($c.To -match '^DWord') { 7 } elseif ($c.To -match '^Binary') { [byte[]]@(7) } elseif ($c.To -match '^MultiString') { [string[]]@('before') } else { 'before' }
                    New-ItemProperty -LiteralPath $path -Name $name -Value $old -PropertyType ($c.To -split ':')[0] -Force | Out-Null
                }
            }
            try {
                $before = Get-PcState
                $said = (& $s.On | Out-String)
                $script:liveOn = @($script:live)
                if (!(Test-Worked $said)) { $failures.Add("$where did not turn on: $($said.Trim())"); continue }
                $on = Get-PcState
                $changes = @(Compare-Pc $before $on)
                if ($changes.Count -eq 0) { $failures.Add("$where says it is on but changed nothing: $($said.Trim())"); continue }
                if (!$expected) {
                    $expected = $changes
                    $report.Add("[$($s.Title)]"); foreach ($c in $changes) { $report.Add("  $($c.Item): $($c.From) -> $($c.To)") }
                    if ($script:liveOn) { $report.Add("  applied straight away: $($script:liveOn -join ', ')") }
                }
                # On twice (for example after resetting the app) must not lose the saved originals.
                & $s.On | Out-Null
                foreach ($c in Compare-Pc $on (Get-PcState)) { $failures.Add("$where is different when turned on twice: $($c.Item)") }
                $script:live = @()
                $said = (& $s.Off | Out-String)
                if (!(Test-Worked $said)) { $failures.Add("$where did not turn off: $($said.Trim())") }
                # Closed programs stay closed; the cards say to open them again.
                foreach ($c in Compare-Pc $before (Get-PcState) | Where-Object { $_.Item -notlike 'program *' -or $_.To -ne '(not set)' }) { $failures.Add("$where was not put back: $($c.Item) was $($c.From), now $($c.To)") }
                if (($script:live -join ',') -ne ($script:liveOn -join ',')) { $failures.Add("$where applies straight away only one way") }
            }
            catch { $failures.Add("$where crashed: $($_.Exception.Message) at $($_.InvocationInfo.ScriptLineNumber) in $($_.InvocationInfo.MyCommand)") }
        }
    }
}
finally {
    [void][OrbitTestRegistry]::RegOverridePredefKey($hklm, [IntPtr]::Zero)
    [void][OrbitTestRegistry]::RegOverridePredefKey($hkcu, [IntPtr]::Zero)
    $fakeLm.Close(); $fakeCu.Close(); $base.Close()
    if ($id -like 'OrbitTuneTest-*') {
        [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree("Software\$id", $false)
        Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

$golden = Join-Path $PSScriptRoot 'Toggles.expected.txt'
if ($Only) { $report }
elseif ($Update) { [IO.File]::WriteAllLines($golden, $report); "Wrote $golden" }
else {
    $saved = if (Test-Path $golden) { [IO.File]::ReadAllLines($golden) } else { @() }
    foreach ($d in Compare-Object @($saved) @($report) -CaseSensitive) { $failures.Add("changes differ from Toggles.expected.txt: $($d.SideIndicator) $($d.InputObject)") }
}
if ($failures.Count) { $failures | ForEach-Object { "FAIL $_" }; exit 1 }
"PASS $($switches.Count) switches: on, on again and off, with default and customised settings"
