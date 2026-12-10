# =====================================================
# CautionTweaks.ps1
# Explicit, individually reversible experiments with real trade-offs.
# These functions are never called by Performance Mode.
# =====================================================

function Get-OrbitCautionBackupDirectory {
    $directory = Join-Path $env:ProgramData 'Orbit Tune\Backups\Caution'
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
    return $directory
}

function Get-OrbitCautionValueState {
    param([string]$Path, [string]$Name)

    $key = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    $exists = $null -ne $key -and $key.GetValueNames() -contains $Name
    [pscustomobject]@{
        Path = $Path
        Name = $Name
        Existed = $exists
        Kind = if ($exists) { $key.GetValueKind($Name).ToString() } else { 'DWord' }
        Value = if ($exists) { $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) } else { $null }
    }
}

function Restore-OrbitRegistryValueState {
    param($State)

    if ($State.Existed) {
        if (!(Test-Path -LiteralPath ([string]$State.Path))) {
            Confirm-OrbitRegKey -Path ([string]$State.Path)
        }
        $propertyType = switch ([string]$State.Kind) {
            'String' { 'String' }
            'ExpandString' { 'ExpandString' }
            'QWord' { 'QWord' }
            'Binary' { 'Binary' }
            'MultiString' { 'MultiString' }
            default { 'DWord' }
        }
        New-ItemProperty -LiteralPath ([string]$State.Path) -Name ([string]$State.Name) -Value $State.Value -PropertyType $propertyType -Force | Out-Null
    }
    else {
        Remove-ItemProperty -LiteralPath ([string]$State.Path) -Name ([string]$State.Name) -ErrorAction SilentlyContinue
    }
}

function Export-OrbitCautionRegistryKey {
    param([string]$PowerShellPath, [string]$OutputPath)

    $nativePath = $PowerShellPath -replace '^HKLM:\\', 'HKLM\' -replace '^HKCU:\\', 'HKCU\'
    try {
        & reg.exe export $nativePath $OutputPath /y *> $null
    }
    catch {
        Write-Log "Caution registry export skipped for $nativePath`: $($_.Exception.Message)" 'WARN'
    }
}

function Save-OrbitCautionBackup {
    param([string]$Name, [array]$Values)

    $directory = Get-OrbitCautionBackupDirectory
    $jsonPath = Join-Path $directory "$Name.json"
    if (Test-Path -LiteralPath $jsonPath) { return $jsonPath }

    $restorePoint = try { New-SlxdeRestorePoint } catch { 'Skipped' }
    [pscustomobject]@{
        Created = (Get-Date).ToString('o')
        RestorePoint = $restorePoint
        Values = @($Values)
    } | ConvertTo-Json -Depth 7 | Set-Content -LiteralPath $jsonPath -Encoding UTF8

    $roots = @($Values | Select-Object -ExpandProperty Path -Unique)
    for ($index = 0; $index -lt $roots.Count; $index++) {
        Export-OrbitCautionRegistryKey -PowerShellPath $roots[$index] -OutputPath (Join-Path $directory "$Name-$index.reg")
    }
    return $jsonPath
}

function Restore-OrbitCautionBackup {
    param([string]$Name)

    $directory = Get-OrbitCautionBackupDirectory
    $jsonPath = Join-Path $directory "$Name.json"
    if (!(Test-Path -LiteralPath $jsonPath)) { return $false }

    $backup = Get-Content -LiteralPath $jsonPath -Raw | ConvertFrom-Json
    # Builds up to 0.23.3.69 saved these backups through a same-named helper from
    # WindowsTweaks.ps1, which recorded only Exists/Value (no path, name or kind).
    # Map those legacy entries back to the one value each caution control changes.
    $legacyTargets = @{
        'memory-integrity'   = @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity'; Name = 'Enabled' }
        'multiplane-overlay' = @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm'; Name = 'OverlayTestMode' }
    }
    foreach ($state in @($backup.Values)) {
        if ([string]::IsNullOrWhiteSpace([string]$state.Path)) {
            if (-not $legacyTargets.ContainsKey($Name)) { throw "The saved $Name backup is incomplete and cannot be restored automatically." }
            $state = [pscustomobject]@{
                Path = $legacyTargets[$Name].Path
                Name = $legacyTargets[$Name].Name
                Existed = [bool]$state.Exists
                Kind = 'DWord'
                Value = $state.Value
            }
        }
        Restore-OrbitRegistryValueState -State $state
    }
    Remove-Item -LiteralPath $jsonPath -Force
    Get-ChildItem -LiteralPath $directory -Filter "$Name-*.reg" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    return $true
}

function Test-OrbitAntiCheatProcessRunning {
    # Match whole process names (or clear prefixes) only. The previous loose 'cod'
    # pattern also matched unrelated apps such as VS Code ("Code").
    $pattern = '^(vgc|vgtray|VALORANT.*|FACEIT.*|faceitservice|EasyAntiCheat.*|BEService.*|BattlEye.*|EAAntiCheat.*|EQU8.*|xhunter.*|GameMon.*|cod|cod\d+.*|BlackOps.*|ModernWarfare.*)$'
    return $null -ne (Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match $pattern } | Select-Object -First 1)
}

function Get-OrbitMemoryIntegrityLockReason {
    # Memory Integrity set by Group Policy/MDM, or locked in UEFI, ignores the
    # registry value Orbit changes; report that instead of claiming success.
    $policy = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeviceGuard' -ErrorAction SilentlyContinue
    if ($null -ne $policy -and ($null -ne $policy.HypervisorEnforcedCodeIntegrity -or $null -ne $policy.EnableVirtualizationBasedSecurity)) {
        return 'Memory Integrity is managed by a Windows policy on this PC (Group Policy, MDM or your organisation), so Orbit Tune will not change it.'
    }
    $scenario = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity' -ErrorAction SilentlyContinue
    if ($null -ne $scenario -and [int]$scenario.Locked -eq 1) {
        return 'Memory Integrity is locked on in firmware (UEFI lock) on this PC, so a registry change would not take effect. Orbit Tune left it unchanged.'
    }
    return $null
}

function Disable-GuiMemoryIntegrity {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    if (Test-OrbitAntiCheatProcessRunning) { return 'Failed - close protected games and anti-cheat clients before changing Memory Integrity.' }
    $lockReason = Get-OrbitMemoryIntegrityLockReason
    if ($lockReason) { return "Failed - $lockReason" }

    try {
        $path = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity'
        $values = @((Get-OrbitCautionValueState -Path $path -Name 'Enabled'))
        Save-OrbitCautionBackup -Name 'memory-integrity' -Values $values | Out-Null
        Set-OrbitRegDword -Path $path -Name 'Enabled' -Value 0
        Write-Log 'Memory Integrity/HVCI disabled after explicit caution confirmation; exact previous value saved'
        return 'Memory Integrity is configured off. Restart required. The previous value and a registry export were saved.'
    }
    catch { return "ERROR: $($_.Exception.Message)" }
}

function Restore-GuiMemoryIntegrity {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        if (!(Restore-OrbitCautionBackup -Name 'memory-integrity')) { return 'Failed - no Orbit Memory Integrity backup was found.' }
        Write-Log 'Previous Memory Integrity/HVCI value restored'
        return 'The previous Memory Integrity configuration was restored. Restart required.'
    }
    catch { return "ERROR: $($_.Exception.Message)" }
}

function Disable-GuiMultiplaneOverlay {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        $path = 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm'
        $values = @((Get-OrbitCautionValueState -Path $path -Name 'OverlayTestMode'))
        Save-OrbitCautionBackup -Name 'multiplane-overlay' -Values $values | Out-Null
        Set-OrbitRegDword -Path $path -Name 'OverlayTestMode' -Value 5
        Write-Log 'Multiplane Overlay disabled for display troubleshooting; exact previous value saved'
        return 'Multiplane Overlay is configured off. Restart required. Keep this only if it resolves flicker, black screens or desktop stutter.'
    }
    catch { return "ERROR: $($_.Exception.Message)" }
}

function Restore-GuiMultiplaneOverlay {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        if (!(Restore-OrbitCautionBackup -Name 'multiplane-overlay')) { return 'Failed - no Orbit Multiplane Overlay backup was found.' }
        Write-Log 'Previous Multiplane Overlay value restored'
        return 'The previous Multiplane Overlay configuration was restored. Restart required.'
    }
    catch { return "ERROR: $($_.Exception.Message)" }
}

function Disable-GuiLargeSendOffload {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        $adapters = @(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object { $_.Status -ne 'Disabled' })
        if ($adapters.Count -eq 0) { return 'Failed - no supported physical network adapters were found.' }

        $directory = Get-OrbitCautionBackupDirectory
        $jsonPath = Join-Path $directory 'large-send-offload.json'
        if (!(Test-Path -LiteralPath $jsonPath)) {
            $states = foreach ($adapter in $adapters) {
                $lso = Get-NetAdapterLso -Name $adapter.Name -ErrorAction SilentlyContinue
                if ($null -ne $lso) {
                    [pscustomobject]@{
                        Name = [string]$adapter.Name
                        InterfaceGuid = [string]$adapter.InterfaceGuid
                        IPv4Enabled = [bool]$lso.IPv4Enabled
                        IPv6Enabled = [bool]$lso.IPv6Enabled
                    }
                }
            }
            if (@($states).Count -eq 0) { return 'Failed - the installed network adapter drivers do not expose Large Send Offload controls.' }
            try { New-SlxdeRestorePoint | Out-Null } catch { }
            [pscustomobject]@{ Created = (Get-Date).ToString('o'); Adapters = @($states) } |
                ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $jsonPath -Encoding UTF8
        }

        foreach ($adapter in $adapters) {
            Disable-NetAdapterLso -Name $adapter.Name -NoRestart -Confirm:$false -ErrorAction SilentlyContinue
        }
        # Some drivers refuse the change; report that instead of claiming success.
        $stillOn = @($adapters | ForEach-Object { Get-NetAdapterLso -Name $_.Name -ErrorAction SilentlyContinue } |
            Where-Object { $_.IPv4Enabled -or $_.IPv6Enabled } | ForEach-Object { $_.Name })
        if ($stillOn.Count -gt 0) {
            return "Failed - the network driver kept Large Send Offload on for: $($stillOn -join ', '). Nothing else was changed; use Restore to clear the saved state."
        }
        Write-Log 'Large Send Offload disabled on supported physical adapters; exact per-adapter state saved'
        return 'Large Send Offload is configured off on supported physical adapters. Reconnect or restart before testing latency and throughput.'
    }
    catch { return "ERROR: $($_.Exception.Message)" }
}

function Restore-GuiLargeSendOffload {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        $jsonPath = Join-Path (Get-OrbitCautionBackupDirectory) 'large-send-offload.json'
        if (!(Test-Path -LiteralPath $jsonPath)) { return 'Failed - no Orbit Large Send Offload backup was found.' }
        $backup = Get-Content -LiteralPath $jsonPath -Raw | ConvertFrom-Json
        foreach ($state in @($backup.Adapters)) {
            $adapter = Get-NetAdapter -Name ([string]$state.Name) -ErrorAction SilentlyContinue
            if ($null -eq $adapter -and $state.InterfaceGuid) {
                $adapter = Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue |
                    Where-Object { [string]$_.InterfaceGuid -eq [string]$state.InterfaceGuid } | Select-Object -First 1
            }
            if ($null -ne $adapter) {
                Set-NetAdapterLso -Name $adapter.Name -IPv4Enabled ([bool]$state.IPv4Enabled) -IPv6Enabled ([bool]$state.IPv6Enabled) -NoRestart -Confirm:$false -ErrorAction Stop
            }
        }
        Remove-Item -LiteralPath $jsonPath -Force
        Write-Log 'Previous per-adapter Large Send Offload state restored'
        return 'The previous Large Send Offload state was restored. Reconnect or restart before testing again.'
    }
    catch { return "ERROR: $($_.Exception.Message)" }
}
