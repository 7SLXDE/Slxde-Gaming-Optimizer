# SystemTools.ps1
# Autoruns, storage health and internet-test helpers used by the Tools window.
# Scans are read-only. Every mutation below either records rollback state or
# delegates to a Windows maintenance command whose scope is shown in the UI.

function Get-SlxdeLabDataFolder {
    # Folder name kept from the old Performance Lab so existing autorun rollback history still works.
    $Folder = Join-Path $env:ProgramData "Orbit Tune\PerformanceLab"
    New-Item -ItemType Directory -Path $Folder -Force | Out-Null
    return $Folder
}

function ConvertTo-SlxdeJson {
    param($InputObject)
    ConvertTo-Json -InputObject $InputObject -Depth 8 -Compress
}

function Get-SlxdeExecutablePath {
    param([AllowNull()][string]$CommandLine)
    if ([string]::IsNullOrWhiteSpace($CommandLine)) { return "" }
    $Expanded = [Environment]::ExpandEnvironmentVariables($CommandLine.Trim())
    if ($Expanded.StartsWith('"')) {
        $End = $Expanded.IndexOf('"', 1)
        if ($End -gt 1) { return $Expanded.Substring(1, $End - 1) }
    }
    $ExeMatch = [regex]::Match($Expanded, '^(.*?\.exe)(?:\s|$)', 'IgnoreCase')
    if ($ExeMatch.Success) { return $ExeMatch.Groups[1].Value }
    return $Expanded
}

function Get-SlxdePublisher {
    param([AllowNull()][string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path) -or !(Test-Path -LiteralPath $Path -PathType Leaf)) { return "Unknown" }
    try {
        $Signature = Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop
        if ($Signature.SignerCertificate) { return $Signature.SignerCertificate.Subject -replace '^CN=', '' -replace ',.*$', '' }
    } catch { }
    try {
        $Company = (Get-Item -LiteralPath $Path -ErrorAction Stop).VersionInfo.CompanyName
        if ($Company) { return $Company }
    } catch { }
    return "Unknown"
}

function Get-SlxdeAutoruns {
    [CmdletBinding()]
    param([switch]$IncludeMicrosoft)

    $Items = [System.Collections.Generic.List[object]]::new()
    $Seen = @{}

    function Add-AutorunItem {
        param(
            [string]$Id, [string]$Name, [string]$Type, [string]$Publisher,
            [string]$Path, [string]$Location, [bool]$Enabled,
            [string]$Classification, [bool]$CanDisable, [string]$StateData = ""
        )
        if ($Seen.ContainsKey($Id)) { return }
        $Seen[$Id] = $true
        if (!$IncludeMicrosoft -and ($Publisher -match 'Microsoft|Windows')) { return }
        $Items.Add([pscustomobject]@{
            Id = $Id; Name = $Name; Type = $Type; Publisher = $Publisher
            Path = $Path; Location = $Location; Enabled = $Enabled
            Classification = $Classification; CanDisable = $CanDisable; StateData = $StateData
        })
    }

    $RunKeys = @(
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce',
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run',
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\RunOnce',
        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'
    )
    foreach ($Key in $RunKeys) {
        if (!(Test-Path $Key)) { continue }
        $Properties = Get-ItemProperty -Path $Key -ErrorAction SilentlyContinue
        foreach ($Property in $Properties.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS' }) {
            $Command = [string]$Property.Value
            $Path = Get-SlxdeExecutablePath $Command
            $Publisher = Get-SlxdePublisher $Path
            $Id = "registry|$Key|$($Property.Name)"
            Add-AutorunItem $Id $Property.Name 'Registry startup' $Publisher $Path $Key $true 'Optional' $true $Command
        }
    }

    $StartupFolders = @(
        [Environment]::GetFolderPath('Startup'),
        [Environment]::GetFolderPath('CommonStartup')
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
    foreach ($Folder in $StartupFolders) {
        foreach ($File in Get-ChildItem -LiteralPath $Folder -File -ErrorAction SilentlyContinue) {
            $Enabled = !$File.Name.EndsWith('.slxde-disabled', [StringComparison]::OrdinalIgnoreCase)
            $Publisher = Get-SlxdePublisher $File.FullName
            Add-AutorunItem "file|$($File.FullName)" $File.BaseName 'Startup folder' $Publisher $File.FullName $Folder $Enabled 'Optional' $true
        }
    }

    try {
        foreach ($Task in Get-ScheduledTask -ErrorAction Stop | Where-Object { $_.TaskPath -notlike '\Microsoft\*' }) {
            $Action = $Task.Actions | Select-Object -First 1
            $Path = if ($Action) { Get-SlxdeExecutablePath ([string]$Action.Execute) } else { "" }
            $Publisher = Get-SlxdePublisher $Path
            $Enabled = $Task.State -ne 'Disabled'
            Add-AutorunItem "task|$($Task.TaskPath)|$($Task.TaskName)" $Task.TaskName 'Scheduled task' $Publisher $Path $Task.TaskPath $Enabled 'Optional' $true
        }
    } catch { }

    try {
        foreach ($Service in Get-CimInstance Win32_Service -ErrorAction Stop | Where-Object { $_.StartMode -eq 'Auto' }) {
            $Path = Get-SlxdeExecutablePath ([string]$Service.PathName)
            $Publisher = Get-SlxdePublisher $Path
            $Class = if ($Publisher -match 'Microsoft|Windows') { 'Windows component' } elseif ($Service.Name -match 'Defend|Security|Anti|EDR') { 'Security software' } else { 'Review service' }
            # Services are inspection-only here. Disabling a service without a
            # complete dependency model is not safe enough for a generic optimiser.
            Add-AutorunItem "service|$($Service.Name)" $Service.DisplayName 'Automatic service' $Publisher $Path $Service.Name $true $Class $false $Service.StartMode
        }
    } catch { }

    $ProtectedRegistry = @(
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'; Names = @('Shell','Userinit'); Type = 'Winlogon' },
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\ShellExecuteHooks'; Names = @(); Type = 'Explorer shell hook' },
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Browser Helper Objects'; Names = @(); Type = 'Browser helper' }
    )
    foreach ($Area in $ProtectedRegistry) {
        if (!(Test-Path $Area.Path)) { continue }
        if ($Area.Names.Count -gt 0) {
            $Values = Get-ItemProperty -Path $Area.Path -ErrorAction SilentlyContinue
            foreach ($Name in $Area.Names) {
                $Value = [string]$Values.$Name
                if ($Value) { Add-AutorunItem "protected|$($Area.Path)|$Name" $Name $Area.Type 'Microsoft Windows' (Get-SlxdeExecutablePath $Value) $Area.Path $true 'Protected system entry' $false $Value }
            }
        } else {
            foreach ($Child in Get-ChildItem -Path $Area.Path -ErrorAction SilentlyContinue) {
                Add-AutorunItem "protected|$($Child.PSPath)" $Child.PSChildName $Area.Type 'Unknown' '' $Area.Path $true 'Inspect only' $false
            }
        }
    }

    return (ConvertTo-SlxdeJson -InputObject @($Items | Sort-Object Type, Name))
}

function Set-SlxdeAutorunEnabled {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$Id, [Parameter(Mandatory)][bool]$Enabled)

    $Folder = Get-SlxdeLabDataFolder
    $HistoryPath = Join-Path $Folder 'autorun-history.json'
    $History = @()
    if (Test-Path $HistoryPath) {
        try { $History = @((Get-Content $HistoryPath -Raw | ConvertFrom-Json)) } catch { $History = @() }
    }

    $Parts = $Id -split '\|', 3
    if ($Parts.Count -lt 2) { throw 'Invalid autorun identifier.' }
    $Kind = $Parts[0]

    switch ($Kind) {
        'registry' {
            if ($Parts.Count -ne 3) { throw 'Invalid registry autorun identifier.' }
            $Key = $Parts[1]; $Name = $Parts[2]
            $Record = $History | Where-Object { $_.Id -eq $Id -and $_.Action -eq 'Disabled' } | Select-Object -Last 1
            if (!$Enabled) {
                $Value = (Get-ItemProperty -Path $Key -Name $Name -ErrorAction Stop).$Name
                $History += [pscustomobject]@{ Id=$Id; Action='Disabled'; At=(Get-Date).ToString('o'); Data=[string]$Value }
                Remove-ItemProperty -Path $Key -Name $Name -ErrorAction Stop
            } else {
                if (!$Record) { throw 'No Orbit Tune rollback record exists for this entry.' }
                New-ItemProperty -Path $Key -Name $Name -Value ([string]$Record.Data) -PropertyType String -Force | Out-Null
                $History += [pscustomobject]@{ Id=$Id; Action='Restored'; At=(Get-Date).ToString('o'); Data=[string]$Record.Data }
            }
        }
        'task' {
            if ($Parts.Count -ne 3) { throw 'Invalid scheduled task identifier.' }
            $TaskPath = $Parts[1]; $TaskName = $Parts[2]
            if ($Enabled) { Enable-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction Stop | Out-Null }
            else { Disable-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction Stop | Out-Null }
            $History += [pscustomobject]@{ Id=$Id; Action=$(if($Enabled){'Restored'}else{'Disabled'}); At=(Get-Date).ToString('o'); Data='' }
        }
        'file' {
            $Path = $Id.Substring(5)
            if ($Enabled) {
                $DisabledPath = if ($Path.EndsWith('.slxde-disabled')) { $Path } else { "$Path.slxde-disabled" }
                if (!(Test-Path -LiteralPath $DisabledPath)) { throw 'The disabled startup file could not be found.' }
                $Target = $DisabledPath.Substring(0, $DisabledPath.Length - '.slxde-disabled'.Length)
                Move-Item -LiteralPath $DisabledPath -Destination $Target -Force
            } else {
                if (!(Test-Path -LiteralPath $Path)) { throw 'The startup file could not be found.' }
                Move-Item -LiteralPath $Path -Destination "$Path.slxde-disabled" -Force
            }
            $History += [pscustomobject]@{ Id=$Id; Action=$(if($Enabled){'Restored'}else{'Disabled'}); At=(Get-Date).ToString('o'); Data='' }
        }
        default { throw 'This entry is inspection-only and cannot be changed by Orbit Tune.' }
    }

    @($History | Select-Object -Last 250) | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $HistoryPath -Encoding UTF8
    return $(if ($Enabled) { 'Autorun entry restored.' } else { 'Autorun entry disabled. A rollback record was saved.' })
}

function Get-SlxdeAutorunHistory {
    $Path = Join-Path (Get-SlxdeLabDataFolder) 'autorun-history.json'
    if (!(Test-Path $Path)) { return '[]' }
    return (Get-Content -LiteralPath $Path -Raw)
}

function Get-SlxdeStorageHealth {
    [CmdletBinding()]
    param()
    $TrimQuery = (& fsutil behavior query DisableDeleteNotify 2>$null | Out-String)
    $TrimEnabled = $TrimQuery -match '=\s*0'
    $Rows = [System.Collections.Generic.List[object]]::new()

    foreach ($Volume in Get-Volume -ErrorAction SilentlyContinue | Where-Object { $_.DriveType -eq 'Fixed' -and $_.DriveLetter }) {
        $Disk = $null; $Physical = $null; $Reliability = $null
        try { $Disk = Get-Partition -DriveLetter $Volume.DriveLetter -ErrorAction Stop | Get-Disk -ErrorAction Stop }
        catch { }
        if ($Disk) {
            try { $Physical = Get-PhysicalDisk -ErrorAction Stop | Where-Object { [string]$_.DeviceId -eq [string]$Disk.Number } | Select-Object -First 1 }
            catch { }
        }
        if ($Physical) {
            try { $Reliability = $Physical | Get-StorageReliabilityCounter -ErrorAction Stop }
            catch { }
        }
        $Media = if ($Physical -and $Physical.MediaType) { [string]$Physical.MediaType } elseif ($Disk -and $Disk.MediaType) { [string]$Disk.MediaType } else { 'Unspecified' }
        $FreePercent = if ($Volume.Size -gt 0) { [math]::Round(($Volume.SizeRemaining / $Volume.Size) * 100, 1) } else { 0 }
        $Warnings = [System.Collections.Generic.List[string]]::new()
        if ($FreePercent -lt 10) { $Warnings.Add('Critically low free space') }
        elseif ($FreePercent -lt 20) { $Warnings.Add('Low free space') }
        if ($Physical -and $Physical.HealthStatus -ne 'Healthy') { $Warnings.Add("Drive health: $($Physical.HealthStatus)") }
        if ($Reliability -and $Reliability.Temperature -ge 70) { $Warnings.Add('High drive temperature') }
        if ($Reliability -and $Reliability.Wear -ge 90) { $Warnings.Add('High SSD wear') }

        $Rows.Add([pscustomobject]@{
            Drive = "$($Volume.DriveLetter):"; Label = [string]$Volume.FileSystemLabel
            FileSystem = [string]$Volume.FileSystem; MediaType = $Media
            Model = if ($Disk) { [string]$Disk.FriendlyName } else { 'Unknown' }
            BusType = if ($Disk) { [string]$Disk.BusType } else { 'Unknown' }
            Health = if ($Physical) { [string]$Physical.HealthStatus } else { [string]$Volume.HealthStatus }
            SizeGB = [math]::Round($Volume.Size / 1GB, 1)
            FreeGB = [math]::Round($Volume.SizeRemaining / 1GB, 1)
            FreePercent = $FreePercent; TrimEnabled = $TrimEnabled
            TemperatureC = if ($Reliability) { $Reliability.Temperature } else { $null }
            WearPercent = if ($Reliability) { $Reliability.Wear } else { $null }
            ReadErrors = if ($Reliability) { $Reliability.ReadErrorsTotal } else { $null }
            WriteErrors = if ($Reliability) { $Reliability.WriteErrorsTotal } else { $null }
            PowerOnHours = if ($Reliability -and $Reliability.PowerOnHours) { [math]::Round([double]$Reliability.PowerOnHours, 0) } else { $null }
            Warning = $Warnings -join '; '
        })
    }
    return (ConvertTo-SlxdeJson -InputObject @($Rows))
}

function Invoke-SlxdeDriveMaintenance {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][ValidatePattern('^[A-Za-z]:?$')][string]$Drive)
    $Letter = $Drive.Substring(0,1).ToUpperInvariant()
    $Volume = Get-Volume -DriveLetter $Letter -ErrorAction Stop
    $Disk = Get-Partition -DriveLetter $Letter -ErrorAction Stop | Get-Disk -ErrorAction Stop
    $Physical = Get-PhysicalDisk -ErrorAction SilentlyContinue | Where-Object { [string]$_.DeviceId -eq [string]$Disk.Number } | Select-Object -First 1
    $Media = if ($Physical) { [string]$Physical.MediaType } else { [string]$Disk.MediaType }
    if ($Media -match 'SSD|Solid') {
        Optimize-Volume -DriveLetter $Letter -ReTrim -Verbose -ErrorAction Stop | Out-String
        return "SSD retrim completed for ${Letter}:. Windows was asked to notify the drive about unused blocks."
    }
    if ($Media -match 'HDD|Hard') {
        Optimize-Volume -DriveLetter $Letter -Defrag -Verbose -ErrorAction Stop | Out-String
        return "Hard-drive optimisation completed for ${Letter}:."
    }
    $Analysis = Optimize-Volume -DriveLetter $Letter -Analyze -Verbose -ErrorAction Stop | Out-String
    return "The media type could not be confirmed, so Orbit Tune only analysed ${Letter}: and made no drive changes.`n`n$Analysis"
}

function Get-SlxdeComponentStoreAnalysis {
    $Output = & dism.exe /Online /Cleanup-Image /AnalyzeComponentStore /English 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { throw $Output.Trim() }
    return $Output.Trim()
}

function Invoke-SlxdeComponentStoreCleanup {
    # Deliberately does not use /ResetBase: installed updates remain uninstallable.
    $Output = & dism.exe /Online /Cleanup-Image /StartComponentCleanup /English 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { throw $Output.Trim() }
    return $Output.Trim()
}

function Get-SlxdeActiveAdapter {
    $Route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
        Sort-Object RouteMetric, InterfaceMetric | Select-Object -First 1
    if (!$Route) { throw 'No active IPv4 internet adapter was found.' }
    $Adapter = Get-NetAdapter -InterfaceIndex $Route.InterfaceIndex -ErrorAction Stop
    return $Adapter
}

function Get-SlxdeNetworkLabPropertyMatches {
    param([Parameter(Mandatory)][string]$AdapterName, [Parameter(Mandatory)][string]$Change)
    $Properties = @(Get-NetAdapterAdvancedProperty -Name $AdapterName -ErrorAction SilentlyContinue)
    return @($Properties | Where-Object {
        $DisplayName = [string]$_.DisplayName
        $RegistryKeyword = [string]$_.RegistryKeyword
        switch ($Change) {
            'InterruptModerationOff' {
                $DisplayName -match '^(Interrupt Moderation|Interrupt Moderation Rate)$' -or
                $RegistryKeyword -match '^\*?InterruptModeration(Rate)?$'
            }
            'EnergyEfficientEthernetOff' {
                $DisplayName -match '^(Energy[- ]Efficient Ethernet|Advanced EEE|Green Ethernet)$' -or
                $RegistryKeyword -match '^(EEE|AdvancedEEE|EnableGreenEthernet|\*EEE)$'
            }
            'RssOn' {
                $DisplayName -match '^Receive Side Scaling$' -or
                $RegistryKeyword -match '^\*RSS$'
            }
            default { $false }
        }
    })
}

function Get-SlxdeNetworkLabAdapter {
    $Adapter = Get-SlxdeActiveAdapter
    $SupportedChanges = @()
    foreach ($Change in @('InterruptModerationOff','EnergyEfficientEthernetOff','RssOn')) {
        if (@(Get-SlxdeNetworkLabPropertyMatches -AdapterName $Adapter.Name -Change $Change).Count -gt 0) {
            $SupportedChanges += $Change
        }
    }
    ConvertTo-SlxdeJson -InputObject ([pscustomobject]@{
        Name=$Adapter.Name
        Description=$Adapter.InterfaceDescription
        LinkSpeed=$Adapter.LinkSpeed
        Status=$Adapter.Status
        SupportedChanges=@($SupportedChanges)
    })
}

function Set-SlxdeNetworkLabChange {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][ValidateSet('InterruptModerationOff','EnergyEfficientEthernetOff','RssOn')][string]$Change)
    $Adapter = Get-SlxdeActiveAdapter
    $TargetValue = if ($Change -eq 'RssOn') { 'Enabled' } else { 'Disabled' }
    $Matches = @(Get-SlxdeNetworkLabPropertyMatches -AdapterName $Adapter.Name -Change $Change)
    if ($Matches.Count -eq 0) {
        return 'UNSUPPORTED: Your active network adapter does not provide this option. Orbit Tune made no changes.'
    }

    $Folder = Get-SlxdeLabDataFolder
    $BackupPath = Join-Path $Folder 'network-lab-pending.json'
    if (Test-Path $BackupPath) { throw 'A network test change is already pending. Keep or revert it before applying another.' }
    $Backup = [pscustomobject]@{
        Adapter=$Adapter.Name; Change=$Change; At=(Get-Date).ToString('o')
        Properties=@($Matches | ForEach-Object { [pscustomobject]@{ DisplayName=$_.DisplayName; DisplayValue=$_.DisplayValue; RegistryValue=@($_.RegistryValue) } })
    }
    $Backup | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $BackupPath -Encoding UTF8
    try {
        foreach ($Property in $Matches) {
            Set-NetAdapterAdvancedProperty -Name $Adapter.Name -DisplayName $Property.DisplayName -DisplayValue $TargetValue -NoRestart -ErrorAction Stop
        }
    } catch {
        $RestoreFailed = $false
        foreach ($Original in $Backup.Properties) {
            try {
                Set-NetAdapterAdvancedProperty -Name $Adapter.Name -DisplayName $Original.DisplayName -RegistryValue @($Original.RegistryValue) -NoRestart -ErrorAction Stop
            } catch {
                try {
                    Set-NetAdapterAdvancedProperty -Name $Adapter.Name -DisplayName $Original.DisplayName -DisplayValue $Original.DisplayValue -NoRestart -ErrorAction Stop
                } catch { $RestoreFailed = $true }
            }
        }
        if (!$RestoreFailed) {
            Remove-Item -LiteralPath $BackupPath -Force -ErrorAction SilentlyContinue
            return 'FAILED: The adapter rejected that setting. Its original value was restored.'
        }
        return 'ROLLBACK_REQUIRED: The adapter rejected that setting and Orbit Tune could not confirm the rollback. Use Put It Back before closing the lab.'
    }
    return "Applied $Change to $($Adapter.Name) for testing. The original values are saved until you keep or revert."
}

function Restore-SlxdeNetworkLabChange {
    $BackupPath = Join-Path (Get-SlxdeLabDataFolder) 'network-lab-pending.json'
    if (!(Test-Path $BackupPath)) { return 'No pending network test change exists.' }
    $Backup = Get-Content -LiteralPath $BackupPath -Raw | ConvertFrom-Json
    foreach ($Property in $Backup.Properties) {
        try {
            Set-NetAdapterAdvancedProperty -Name $Backup.Adapter -DisplayName $Property.DisplayName -RegistryValue @($Property.RegistryValue) -NoRestart -ErrorAction Stop
        } catch {
            Set-NetAdapterAdvancedProperty -Name $Backup.Adapter -DisplayName $Property.DisplayName -DisplayValue $Property.DisplayValue -NoRestart -ErrorAction Stop
        }
    }
    Remove-Item -LiteralPath $BackupPath -Force
    return "Restored the original network settings for $($Backup.Adapter)."
}

function Keep-SlxdeNetworkLabChange {
    $BackupPath = Join-Path (Get-SlxdeLabDataFolder) 'network-lab-pending.json'
    if (!(Test-Path $BackupPath)) { return 'No pending network test change exists.' }
    Remove-Item -LiteralPath $BackupPath -Force
    return 'Network test change kept. The temporary rollback record was closed.'
}
