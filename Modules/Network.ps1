# =====================================================
# Network.ps1
# Network tweaks
# =====================================================

function Get-SlxdeDnsBackupPath {
    $Folder = Join-Path $env:ProgramData "Orbit Tune\Network"
    New-Item -ItemType Directory -Path $Folder -Force | Out-Null
    return (Join-Path $Folder "dns-backup.json")
}

function Get-SlxdeActiveInternetAdapter {
    try {
        $Candidates = foreach ($Route in @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -AddressFamily IPv4 -ErrorAction SilentlyContinue |
            Where-Object { $_.State -eq 'Alive' -or !$_.State })) {
            $Adapter = Get-NetAdapter -InterfaceIndex $Route.InterfaceIndex -ErrorAction SilentlyContinue
            if (!$Adapter -or $Adapter.Status -ne 'Up' -or !$Adapter.HardwareInterface) { continue }
            $IpInterface = Get-NetIPInterface -InterfaceIndex $Route.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue
            [pscustomobject]@{
                Adapter = $Adapter
                Metric = ([int]$Route.RouteMetric + [int]$IpInterface.InterfaceMetric)
            }
        }
        $Best = $Candidates | Sort-Object Metric | Select-Object -First 1
        if ($Best) { return $Best.Adapter }
    }
    catch {}

    $Configurations = @(Get-NetIPConfiguration -ErrorAction SilentlyContinue |
        Where-Object { $_.NetAdapter.Status -eq 'Up' -and $_.IPv4DefaultGateway })
    foreach ($Configuration in $Configurations) {
        $Adapter = Get-NetAdapter -InterfaceIndex $Configuration.InterfaceIndex -ErrorAction SilentlyContinue
        if ($Adapter -and $Adapter.HardwareInterface) { return $Adapter }
    }
    return (Get-NetAdapter -Physical -ErrorAction SilentlyContinue |
        Where-Object { $_.Status -eq 'Up' } |
        Sort-Object LinkSpeed -Descending |
        Select-Object -First 1)
}

function Test-OrbitWifiAdapter {
    param($Adapter)
    if (!$Adapter) { return $false }
    $identity = @($Adapter.Name, $Adapter.InterfaceDescription, $Adapter.MediaType, $Adapter.PhysicalMediaType) -join ' '
    return ($identity -match '(?i)Wi-?Fi|Wireless|802\.11|Native\s+802\.11')
}

function Get-OrbitSupportedAdapterValue {
    param($Property, [string[]]$PreferredValues)
    $valid = @($Property.ValidDisplayValues | ForEach-Object { [string]$_ } | Where-Object { $_ })
    if ($valid.Count -eq 0) { return $PreferredValues | Select-Object -First 1 }
    foreach ($preferred in $PreferredValues) {
        # Intel numbers its options ("5. Highest"), so compare without the number.
        $match = $valid | Where-Object { $_ -ieq $preferred -or ($_ -replace '^\d+\.\s+', '') -ieq $preferred } | Select-Object -First 1
        if ($match) { return $match }
    }
    return $null
}

function Get-OrbitAdapterPropertyMatches {
    param([string]$AdapterName, [array]$Targets)
    $properties = @(Get-NetAdapterAdvancedProperty -Name $AdapterName -ErrorAction SilentlyContinue)
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $found = [System.Collections.Generic.List[object]]::new()
    foreach ($target in $Targets) {
        foreach ($property in @($properties | Where-Object { $_.DisplayName -match $target.Pattern })) {
            if (!$seen.Add([string]$property.DisplayName)) { continue }
            $value = Get-OrbitSupportedAdapterValue -Property $property -PreferredValues @($target.Values)
            if (!$value) { continue }
            $found.Add([pscustomobject]@{ Property=$property; TargetValue=[string]$value; Label=[string]$target.Label })
        }
    }
    return $found.ToArray()
}

function Get-OrbitWifiBackupPath {
    $folder = Join-Path $env:ProgramData 'Orbit Tune\Network'
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    return (Join-Path $folder 'wifi-gaming-profile-backup.json')
}

function Get-GuiActiveConnectionStateJson {
    try {
        $adapter = Get-SlxdeActiveInternetAdapter
        if (!$adapter) {
            return ([pscustomobject]@{ available=$false; isWifi=$false; adapter=''; description='No active physical internet adapter found.' } | ConvertTo-Json -Compress)
        }
        return ([pscustomobject]@{
            available = $true
            isWifi = [bool](Test-OrbitWifiAdapter $adapter)
            adapter = [string]$adapter.Name
            description = [string]$adapter.InterfaceDescription
            linkSpeed = [string]$adapter.LinkSpeed
        } | ConvertTo-Json -Compress)
    }
    catch { return ([pscustomobject]@{ available=$false; isWifi=$false; adapter=''; description=$_.Exception.Message } | ConvertTo-Json -Compress) }
}

function Enable-GuiWifiGamingProfile {
    if (!(Assert-Admin)) { return 'Failed - run Orbit Tune as Administrator.' }
    try {
        $adapter = Get-SlxdeActiveInternetAdapter
        if (!$adapter) { return 'Failed - no active physical internet adapter was found.' }
        if (!(Test-OrbitWifiAdapter $adapter)) { return 'Failed - the active default-route adapter is not Wi-Fi. This profile is only shown and applied to an active wireless connection.' }

        $backupPath = Get-OrbitWifiBackupPath
        if (Test-Path -LiteralPath $backupPath) {
            $existing = Get-Content -LiteralPath $backupPath -Raw | ConvertFrom-Json
            if ($existing.Adapter -ne $adapter.Name) {
                return "Failed - a Wi-Fi profile backup exists for '$($existing.Adapter)'. Restore it before applying the profile to '$($adapter.Name)'."
            }
            return "Wi-Fi Gaming Profile is already applied to $($adapter.Name)."
        }

        $targets = @(
            @{ Pattern='(?i)^Transmit Power$|Transmission Power'; Values=@('Highest','Maximum','100%'); Label='Transmit power' },
            @{ Pattern='(?i)MIMO.*Power.*Save|SMPS'; Values=@('No SMPS','Disabled','Off'); Label='MIMO power saving' },
            @{ Pattern='(?i)^Roaming Aggressiveness$|Roaming Sensitivity'; Values=@('Lowest','Minimum','1. Lowest'); Label='Roaming aggressiveness' },
            @{ Pattern='(?i)Packet Coalescing'; Values=@('Disabled','Off'); Label='Packet coalescing' },
            @{ Pattern='(?i)U-?APSD|WMM Power Save'; Values=@('Disabled','Off'); Label='U-APSD' },
            @{ Pattern='(?i)Global.*BG.*Scan|Background.*Scan.*Block'; Values=@('Always','Enabled','On'); Label='Background scan blocking' },
            @{ Pattern='(?i)^Throughput Booster$|Throughput Enhancement'; Values=@('Disabled','Off'); Label='Throughput booster' },
            @{ Pattern='(?i)^802\.11n/ac/ax|802\.11.*(?:ax|be).*Mode|^HT Mode$|VHT Mode|HE Mode'; Values=@('802.11be','802.11ax','802.11ac','VHT Mode','HT Mode','Enabled'); Label='Highest wireless standard' },
            @{ Pattern='(?i)^Wireless Mode(?: for .+)?$'; Values=@('Auto','Automatic'); Label='Wireless mode' },
            @{ Pattern='(?i)^Preferred Band$|Band Preference'; Values=@('Prefer 6GHz band','Prefer 6 GHz band','6GHz','6 GHz'); Label='Preferred band' },
            @{ Pattern='(?i)6\s*GHz.*(?:Mode|Band)|Ultra High Band'; Values=@('Enabled','On','Auto'); Label='6 GHz mode' }
        )
        $propertyMatches = @(Get-OrbitAdapterPropertyMatches -AdapterName $adapter.Name -Targets $targets)
        if ($propertyMatches.Count -eq 0) { return "Failed - $($adapter.InterfaceDescription) does not expose recognised Wi-Fi tuning properties through its installed driver." }

        $saved = foreach ($match in $propertyMatches) {
            [pscustomobject]@{
                DisplayName = [string]$match.Property.DisplayName
                DisplayValue = [string]$match.Property.DisplayValue
                RegistryValue = @($match.Property.RegistryValue)
            }
        }
        [pscustomobject]@{
            Adapter = [string]$adapter.Name
            InterfaceDescription = [string]$adapter.InterfaceDescription
            Created = (Get-Date).ToString('o')
            Properties = @($saved)
        } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $backupPath -Encoding UTF8

        $changes = New-Object System.Collections.Generic.List[string]
        $applied = 0
        foreach ($match in $propertyMatches) {
            try {
                Set-NetAdapterAdvancedProperty -Name $adapter.Name -DisplayName $match.Property.DisplayName -DisplayValue $match.TargetValue -NoRestart -ErrorAction Stop
                $changes.Add("$($match.Label): $($match.TargetValue)")
                $applied++
            }
            catch { $changes.Add("$($match.Label): driver rejected $($match.TargetValue)") }
        }
        if ($applied -eq 0) {
            Remove-Item -LiteralPath $backupPath -Force -ErrorAction SilentlyContinue
            return "Failed - $($adapter.InterfaceDescription) exposed recognised controls but rejected every supported value.`n`n$($changes -join "`n")"
        }
        Write-Log "Wi-Fi Gaming Profile applied to $($adapter.Name) with $applied of $($changes.Count) recognised controls"
        return "Wi-Fi Gaming Profile applied to $($adapter.Name).`n`n$($changes -join "`n")`n`nOnly properties exposed by the installed wireless driver were touched. Reconnect or restart if changes do not take effect immediately."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiWifiGamingProfile {
    if (!(Assert-Admin)) { return 'Failed - run Orbit Tune as Administrator.' }
    try {
        $backupPath = Get-OrbitWifiBackupPath
        if (!(Test-Path -LiteralPath $backupPath)) { return 'Failed - no Wi-Fi Gaming Profile backup exists yet.' }
        $backup = Get-Content -LiteralPath $backupPath -Raw | ConvertFrom-Json
        $restored = 0
        foreach ($property in @($backup.Properties)) {
            try {
                $registry = @($property.RegistryValue)
                if ($registry.Count -gt 0 -and $null -ne $registry[0]) {
                    Set-NetAdapterAdvancedProperty -Name $backup.Adapter -DisplayName $property.DisplayName -RegistryValue $registry -NoRestart -ErrorAction Stop
                }
                else {
                    Set-NetAdapterAdvancedProperty -Name $backup.Adapter -DisplayName $property.DisplayName -DisplayValue $property.DisplayValue -NoRestart -ErrorAction Stop
                }
                $restored++
            }
            catch {}
        }
        Remove-Item -LiteralPath $backupPath -Force
        Write-Log "Wi-Fi Gaming Profile restored for $($backup.Adapter)"
        return "Wi-Fi Gaming Profile restored $restored saved driver properties for $($backup.Adapter). Reconnect or restart if the adapter does not refresh immediately."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Invoke-GuiOptimiseDns {
    if (!(Assert-Admin)) { return "Failed - run the app as Administrator" }

    $DnsChanged = $false
    try {
        $Adapter = Get-SlxdeActiveInternetAdapter
        if (!$Adapter) { return "Failed: no active internet adapter was found." }

        $BackupPath = Get-SlxdeDnsBackupPath
        $NewBackup = !(Test-Path $BackupPath)
        if ($NewBackup) {
            $CurrentDns = Get-DnsClientServerAddress -InterfaceIndex $Adapter.ifIndex -AddressFamily IPv4 -ErrorAction Stop
            $InterfaceGuid = [Guid]([string]$Adapter.InterfaceGuid)
            $Guid = $InterfaceGuid.ToString('B')
            $RegistryPath = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$Guid"
            $ManualNameServer = (Get-ItemProperty -LiteralPath $RegistryPath -Name NameServer -ErrorAction SilentlyContinue).NameServer

            [pscustomobject]@{
                InterfaceGuid = $InterfaceGuid.ToString()
                InterfaceAlias = $Adapter.Name
                WasAutomatic = [string]::IsNullOrWhiteSpace([string]$ManualNameServer)
                ServerAddresses = @($CurrentDns.ServerAddresses)
                SavedAt = (Get-Date).ToString('o')
            } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $BackupPath -Encoding UTF8
        }

        $Providers = @(
            [pscustomobject]@{ Name = 'Cloudflare'; Primary = '1.1.1.1'; Addresses = @('1.1.1.1', '1.0.0.1') },
            [pscustomobject]@{ Name = 'Google'; Primary = '8.8.8.8'; Addresses = @('8.8.8.8', '8.8.4.4') },
            [pscustomobject]@{ Name = 'Quad9'; Primary = '9.9.9.9'; Addresses = @('9.9.9.9', '149.112.112.112') }
        )
        $TestNames = @('microsoft.com', 'cloudflare.com', 'github.com', 'activision.com')
        $Results = [System.Collections.Generic.List[object]]::new()

        foreach ($Provider in $Providers) {
            $Times = [System.Collections.Generic.List[double]]::new()
            foreach ($TestName in $TestNames) {
                try {
                    $Stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
                    Resolve-DnsName -Name $TestName -Type A -Server $Provider.Primary -DnsOnly -NoHostsFile -QuickTimeout -ErrorAction Stop | Out-Null
                    $Stopwatch.Stop()
                    [void]$Times.Add($Stopwatch.Elapsed.TotalMilliseconds)
                }
                catch {}
            }

            if ($Times.Count -ge 3) {
                $Average = ($Times | Measure-Object -Average).Average
                [void]$Results.Add([pscustomobject]@{
                    Name = $Provider.Name
                    Addresses = $Provider.Addresses
                    Successes = $Times.Count
                    AverageMs = [Math]::Round([double]$Average, 1)
                })
            }
        }

        if ($Results.Count -eq 0) {
            if ($NewBackup) { Remove-Item -LiteralPath $BackupPath -Force -ErrorAction SilentlyContinue }
            # VPNs (NordVPN, Proton, Mullvad...) block DNS servers other than their own to stop leaks, and set DNS themselves.
            $Vpn = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' -and "$($_.Name) $($_.InterfaceDescription)" -match '(?i)NordLynx|WireGuard|TAP-Windows|OpenVPN|Wintun|ProtonVPN|Mullvad|Surfshark|ExpressVPN|PANGP|AnyConnect|Fortinet|VPN' } | Select-Object -First 1)
            if ($Vpn) {
                return "Failed - your VPN ($($Vpn[0].Name)) is on. VPNs block other DNS servers and use their own, so DNS can't be tested or changed while it's connected. Turn the VPN off and try again, or pick a DNS server in your VPN app. Your DNS was not changed."
            }
            return "Failed - your network blocked every test lookup to Cloudflare, Google and Quad9, so the fastest one couldn't be found. This usually means a VPN, firewall or router is controlling DNS. Your DNS was not changed."
        }

        $Winner = $Results | Sort-Object AverageMs | Select-Object -First 1
        Set-DnsClientServerAddress -InterfaceIndex $Adapter.ifIndex -ServerAddresses $Winner.Addresses -ErrorAction Stop
        $DnsChanged = $true
        Clear-DnsClientCache -ErrorAction SilentlyContinue

        $AppliedDns = @(Get-DnsClientServerAddress -InterfaceIndex $Adapter.ifIndex -AddressFamily IPv4 -ErrorAction Stop).ServerAddresses
        foreach ($ExpectedAddress in $Winner.Addresses) {
            if ($AppliedDns -notcontains $ExpectedAddress) {
                throw "Windows did not retain the expected DNS server $ExpectedAddress."
            }
        }

        Resolve-DnsName -Name 'microsoft.com' -Type A -Server $Winner.Addresses[0] -DnsOnly -QuickTimeout -ErrorAction Stop | Out-Null

        $ResultLines = $Results | Sort-Object AverageMs | ForEach-Object {
            "$($_.Name): $($_.AverageMs) ms ($($_.Successes)/$($TestNames.Count) successful)"
        }

        Write-Log "DNS optimiser selected $($Winner.Name) on $($Adapter.Name)"
        return "DNS optimised successfully.`n`nAdapter: $($Adapter.Name)`nSelected: $($Winner.Name)`nServers: $($Winner.Addresses -join ', ')`n`nMeasured DNS lookup times:`n$($ResultLines -join "`n")`n`nYour previous DNS settings were saved and can be restored from the Network page."
    }
    catch {
        $FailureMessage = $_.Exception.Message
        if ($DnsChanged) {
            $RestoreResult = Restore-GuiDnsSettings
            Write-Log "DNS optimiser failed after changing DNS; rollback result: $RestoreResult" "ERROR"
            return "Failed: $FailureMessage`n`nThe previous DNS settings were restored automatically."
        }
        Write-Log "DNS optimiser failed before changing DNS: $FailureMessage" "ERROR"
        return "Failed: $FailureMessage`n`nYour DNS settings were not changed."
    }
}

function Restore-GuiDnsSettings {
    if (!(Assert-Admin)) { return "Failed - run the app as Administrator" }

    try {
        $BackupPath = Get-SlxdeDnsBackupPath
        if (!(Test-Path $BackupPath)) { return "No saved DNS settings were found." }

        $Backup = Get-Content -LiteralPath $BackupPath -Raw -ErrorAction Stop | ConvertFrom-Json
        $Adapter = Get-NetAdapter -ErrorAction SilentlyContinue |
            Where-Object { $_.InterfaceGuid.ToString() -eq [string]$Backup.InterfaceGuid } |
            Select-Object -First 1
        if (!$Adapter) {
            $Adapter = Get-NetAdapter -Name ([string]$Backup.InterfaceAlias) -ErrorAction SilentlyContinue
        }
        if (!$Adapter) { return "Failed: the adapter saved in the DNS backup is no longer available." }

        if ([bool]$Backup.WasAutomatic) {
            Set-DnsClientServerAddress -InterfaceIndex $Adapter.ifIndex -ResetServerAddresses -ErrorAction Stop
            $RestoredTo = 'Automatic (DHCP)'
        }
        else {
            $Addresses = @($Backup.ServerAddresses | Where-Object { $_ })
            if ($Addresses.Count -eq 0) {
                Set-DnsClientServerAddress -InterfaceIndex $Adapter.ifIndex -ResetServerAddresses -ErrorAction Stop
                $RestoredTo = 'Automatic (DHCP)'
            }
            else {
                Set-DnsClientServerAddress -InterfaceIndex $Adapter.ifIndex -ServerAddresses $Addresses -ErrorAction Stop
                $RestoredTo = $Addresses -join ', '
            }
        }

        Clear-DnsClientCache -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $BackupPath -Force -ErrorAction SilentlyContinue
        Write-Log "Restored DNS settings on $($Adapter.Name)"
        return "DNS settings restored successfully.`n`nAdapter: $($Adapter.Name)`nRestored to: $RestoredTo"
    }
    catch {
        Write-Log "DNS restore failed: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

