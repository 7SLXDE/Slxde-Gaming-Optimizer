# Orbit Tune - simple EXM-inspired additions.
# These controls intentionally expose plain actions while keeping exact state backups underneath.

function Get-OrbitSimpleBackupRoot {
    $root = Join-Path $env:ProgramData 'Orbit Tune\Backups\SimpleAdditions'
    New-Item -ItemType Directory -Path $root -Force | Out-Null
    return $root
}

function Get-OrbitRegSnapshot {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string]$Name)
    $exists = Test-Path -LiteralPath $Path
    $valueExists = $false; $value = $null; $kind = $null
    if ($exists) {
        try {
            $key = Get-Item -LiteralPath $Path -ErrorAction Stop
            $valueExists = @($key.GetValueNames()) -contains $Name
            if ($valueExists) { $value = $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames); $kind = [string]$key.GetValueKind($Name) }
        } catch { throw }
    }
    [ordered]@{ path=$Path; name=$Name; pathExisted=$exists; valueExisted=$valueExists; value=$value; kind=$kind }
}

function Restore-OrbitRegSnapshot {
    param([Parameter(Mandatory=$true)]$State)
    if ($State.valueExisted) {
        if (!(Test-Path -LiteralPath $State.path)) { New-Item -Path $State.path -Force | Out-Null }
        $propertyType = switch ([string]$State.kind) {
            'DWord' {'DWord'} 'QWord' {'QWord'} 'Binary' {'Binary'} 'ExpandString' {'ExpandString'} 'MultiString' {'MultiString'} default {'String'}
        }
        New-ItemProperty -LiteralPath $State.path -Name $State.name -Value $State.value -PropertyType $propertyType -Force | Out-Null
    } else {
        Remove-ItemProperty -LiteralPath $State.path -Name $State.name -ErrorAction SilentlyContinue
    }
}

function Save-OrbitRegBackup {
    param([string]$Name,[array]$States)
    $file = Join-Path (Get-OrbitSimpleBackupRoot) ($Name + '.json')
    if (!(Test-Path -LiteralPath $file)) { @($States) | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $file -Encoding UTF8 }
    return $file
}

function Restore-OrbitRegBackup {
    param([string]$Name)
    $file = Join-Path (Get-OrbitSimpleBackupRoot) ($Name + '.json')
    if (!(Test-Path -LiteralPath $file)) { return $false }
    $states = @((Get-Content -LiteralPath $file -Raw | ConvertFrom-Json))
    foreach ($state in $states) { Restore-OrbitRegSnapshot -State $state }
    Remove-Item -LiteralPath $file -Force -ErrorAction Stop
    return $true
}

function Disable-GuiWindowsCopilot {
    try {
        $items = @(
            (Get-OrbitRegSnapshot 'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot'),
            (Get-OrbitRegSnapshot 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot')
        )
        Save-OrbitRegBackup 'windows-copilot' $items | Out-Null
        foreach ($p in @('HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot','HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot')) {
            if (!(Test-Path $p)) { New-Item -Path $p -Force | Out-Null }
            New-ItemProperty -Path $p -Name TurnOffWindowsCopilot -Value 1 -PropertyType DWord -Force | Out-Null
        }
        return 'Windows Copilot disabled. Your previous Copilot policy values were backed up.'
    } catch { return "ERROR: $($_.Exception.Message)" }
}
function Restore-GuiWindowsCopilot {
    try { if (Restore-OrbitRegBackup 'windows-copilot') { return 'Windows Copilot settings restored to their saved values.' }; return 'No Copilot backup was found.' }
    catch { return "ERROR: $($_.Exception.Message)" }
}

function Get-OrbitServiceSnapshot {
    param([string]$Name)
    $svc = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if (!$svc) { return $null }
    $reg = "HKLM:\SYSTEM\CurrentControlSet\Services\$Name"
    $start = (Get-ItemProperty -LiteralPath $reg -Name Start -ErrorAction Stop).Start
    [ordered]@{ name=$Name; start=$start; wasRunning=($svc.Status -eq 'Running'); dependents=@($svc.DependentServices | Where-Object { $_.Status -eq 'Running' } | ForEach-Object { [string]$_.Name }) }
}
function Save-OrbitServiceBackup {
    param([string]$Name,[array]$States)
    $file = Join-Path (Get-OrbitSimpleBackupRoot) ($Name + '.json')
    if (!(Test-Path $file)) { @($States | Where-Object { $_ }) | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $file -Encoding UTF8 }
    return $file
}
function Restore-OrbitServiceBackup {
    param([string]$Name)
    $file = Join-Path (Get-OrbitSimpleBackupRoot) ($Name + '.json')
    if (!(Test-Path $file)) { return $false }
    $states = @((Get-Content -LiteralPath $file -Raw | ConvertFrom-Json))
    foreach ($state in $states) {
        $reg = "HKLM:\SYSTEM\CurrentControlSet\Services\$($state.name)"
        if ($null -eq $state.start -or !(Test-Path $reg)) { throw "Cannot restore service $($state.name); backup retained." }
        $type = switch ([int]$state.start) { 2 { 'Automatic' } 3 { 'Manual' } 4 { 'Disabled' } default { throw 'Unsupported service startup type; backup retained.' } }
        Set-Service -Name $state.name -StartupType $type -ErrorAction Stop
        if ($state.wasRunning) { Start-Service -Name $state.name -ErrorAction Stop }
        else { Stop-Service -Name $state.name -Force -ErrorAction Stop }
        foreach ($dependent in @($state.dependents)) { if ($dependent) { Start-Service -Name $dependent -ErrorAction SilentlyContinue } }
    }
    Remove-Item -LiteralPath $file -Force -ErrorAction Stop
    return $true
}

function Disable-GuiBluetoothServices {
    try {
        $names = @('bthserv','BTAGService')
        $states = @($names | ForEach-Object { Get-OrbitServiceSnapshot $_ } | Where-Object { $_ })
        if ($states.Count -eq 0) { return 'No supported Bluetooth services were found on this PC.' }
        Save-OrbitServiceBackup 'bluetooth-services' $states | Out-Null
        # -Force also stops the per-user Bluetooth service that depends on these; Windows refuses otherwise.
        foreach ($state in $states) { Stop-Service -Name $state.name -Force -ErrorAction Stop; Set-Service -Name $state.name -StartupType Disabled -ErrorAction Stop }
        return 'Bluetooth services disabled. Bluetooth devices will stop working until you restore this setting.'
    } catch { return "ERROR: $($_.Exception.Message)" }
}
function Restore-GuiBluetoothServices {
    try { if (Restore-OrbitServiceBackup 'bluetooth-services') { return 'Bluetooth services restored to their saved startup state.' }; return 'No Bluetooth services backup was found.' }
    catch { return "ERROR: $($_.Exception.Message)" }
}

function Disable-GuiPrintingServices {
    try {
        $states = @((Get-OrbitServiceSnapshot 'Spooler')) | Where-Object { $_ }
        if ($states.Count -eq 0) { return 'Windows Print Spooler was not found.' }
        Save-OrbitServiceBackup 'printing-services' $states | Out-Null
        Stop-Service -Name Spooler -Force -ErrorAction Stop
        Set-Service -Name Spooler -StartupType Disabled -ErrorAction Stop
        return 'Printing services disabled. Printing will not work until you restore this setting.'
    } catch { return "ERROR: $($_.Exception.Message)" }
}
function Restore-GuiPrintingServices {
    try { if (Restore-OrbitServiceBackup 'printing-services') { return 'Printing services restored to their saved startup state.' }; return 'No printing services backup was found.' }
    catch { return "ERROR: $($_.Exception.Message)" }
}
