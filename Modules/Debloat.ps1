# =====================================================
# Debloat.ps1
# Debloat page options with exact, per-option backups.
# Every option records the state it changes before the first change (re-applying
# never overwrites that record) and Restore-OrbitDebloat puts back exactly that
# state: registry values, service start types, scheduled tasks, optional Windows
# features, hibernation and USB selective suspend.
# =====================================================

function New-OrbitDebloatReg {
    param([string]$Path, [string]$Name, $Value, [string]$Type = 'DWord', [switch]$Remove)
    return @{ Path = $Path; Name = $Name; Value = $Value; Type = $Type; Remove = [bool]$Remove }
}

function Get-OrbitDebloatDefinitions {
    $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    $adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    $sys = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'
    $wsearch = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search'

    # Backup = shared backup name for options that change exactly the same values as a
    # standalone Orbit toggle, so applying both never records an already-changed value.
    return [ordered]@{
        'CopilotOff' = @{ Registry = @(
            (New-OrbitDebloatReg 'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1),
            (New-OrbitDebloatReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1)) }
        'WidgetsOff' = @{ Registry = @(
            (New-OrbitDebloatReg 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests' 0),
            (New-OrbitDebloatReg $adv 'TaskbarDa' 0)) }
        'TeamsChatOff' = @{ Registry = @((New-OrbitDebloatReg $adv 'TaskbarMn' 0)) }
        'ConsumerExperiencesOff' = @{ Registry = @(
            (New-OrbitDebloatReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableWindowsConsumerFeatures' 1),
            (New-OrbitDebloatReg $cdm 'SilentInstalledAppsEnabled' 0),
            (New-OrbitDebloatReg $cdm 'ContentDeliveryAllowed' 0)) }
        'SuggestedAppsOff' = @{ Registry = @(
            (New-OrbitDebloatReg $cdm 'SubscribedContent-338388Enabled' 0),
            (New-OrbitDebloatReg $cdm 'SystemPaneSuggestionsEnabled' 0)) }
        'TipsOff' = @{ Registry = @(
            (New-OrbitDebloatReg $cdm 'SubscribedContent-338389Enabled' 0),
            (New-OrbitDebloatReg $cdm 'SoftLandingEnabled' 0)) }
        'AdvertisingIdOff' = @{ Registry = @((New-OrbitDebloatReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' 'Enabled' 0)) }
        'ActivityHistoryOff' = @{ Registry = @(
            (New-OrbitDebloatReg $sys 'EnableActivityFeed' 0),
            (New-OrbitDebloatReg $sys 'PublishUserActivities' 0),
            (New-OrbitDebloatReg $sys 'UploadUserActivities' 0)) }
        'ClipboardSyncOff' = @{ Registry = @(
            (New-OrbitDebloatReg 'HKCU:\Software\Microsoft\Clipboard' 'EnableClipboardHistory' 0),
            (New-OrbitDebloatReg $sys 'AllowCrossDeviceClipboard' 0)) }
        'SpotlightOff' = @{ Registry = @(
            (New-OrbitDebloatReg $cdm 'RotatingLockScreenEnabled' 0),
            (New-OrbitDebloatReg $cdm 'RotatingLockScreenOverlayEnabled' 0),
            (New-OrbitDebloatReg $cdm 'SubscribedContent-338387Enabled' 0)) }
        'EdgeStartupBoostOff' = @{ Registry = @(
            (New-OrbitDebloatReg 'HKCU:\Software\Policies\Microsoft\Edge' 'StartupBoostEnabled' 0),
            (New-OrbitDebloatReg 'HKCU:\Software\Policies\Microsoft\Edge' 'BackgroundModeEnabled' 0)) }
        'TailoredExperiencesOff' = @{ Backup = 'tailored-experiences'; Registry = @(
            (New-OrbitDebloatReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' 'TailoredExperiencesWithDiagnosticDataEnabled' 0),
            (New-OrbitDebloatReg $cdm 'SubscribedContent-338393Enabled' 0)) }
        'FeedbackPromptsOff' = @{ Backup = 'feedback-prompts'; Registry = @(
            (New-OrbitDebloatReg 'HKCU:\Software\Microsoft\Siuf\Rules' 'NumberOfSIUFInPeriod' 0),
            (New-OrbitDebloatReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'DoNotShowFeedbackNotifications' 1)) }
        'SetupSuggestionsOff' = @{ Backup = 'setup-suggestions'; Registry = @(
            (New-OrbitDebloatReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' 'ScoobeSystemSettingEnabled' 0),
            (New-OrbitDebloatReg $cdm 'SubscribedContent-310093Enabled' 0)) }
        'SearchHighlightsOff' = @{ Backup = 'search-highlights'; Registry = @(
            (New-OrbitDebloatReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings' 'IsDynamicSearchBoxEnabled' 0),
            (New-OrbitDebloatReg $wsearch 'EnableDynamicContentInWSB' 0)) }
        'LockNotificationsOff' = @{ Backup = 'lock-screen-notifications'; Registry = @(
            (New-OrbitDebloatReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings' 'NOC_GLOBAL_SETTING_ALLOW_TOASTS_ABOVE_LOCK' 0)) }
        'AppLaunchTrackingOff' = @{ Registry = @((New-OrbitDebloatReg $adv 'Start_TrackProgs' 0)) }
        'LanguageTrackingOff' = @{ Registry = @((New-OrbitDebloatReg 'HKCU:\Control Panel\International\User Profile' 'HttpAcceptLanguageOptOut' 1)) }
        'SearchCloudOff' = @{ Registry = @(
            (New-OrbitDebloatReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'BingSearchEnabled' 0),
            (New-OrbitDebloatReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'CortanaConsent' 0),
            (New-OrbitDebloatReg $wsearch 'AllowCloudSearch' 0)) }
        'DOSoloMode' = @{ Registry = @(
            (New-OrbitDebloatReg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config' 'DODownloadMode' 0),
            (New-OrbitDebloatReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization' 'DODownloadMode' 0)) }
        'StoreAutoUpdatesOff' = @{ Registry = @((New-OrbitDebloatReg 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsStore' 'AutoDownload' 2)) }
        'OfficeTasksOff' = @{ Tasks = @(
            '\Microsoft\Office\Office Automatic Updates 2.0',
            '\Microsoft\Office\Office ClickToRun Service Monitor',
            '\Microsoft\Office\OfficeTelemetryAgentFallBack2016',
            '\Microsoft\Office\OfficeTelemetryAgentLogOn2016') }
        'StickyKeysGuard' = @{ Backup = 'sticky-key-prompts'; Registry = @(
            (New-OrbitDebloatReg 'HKCU:\Control Panel\Accessibility\StickyKeys' 'Flags' '506' 'String'),
            (New-OrbitDebloatReg 'HKCU:\Control Panel\Accessibility\Keyboard Response' 'Flags' '122' 'String'),
            (New-OrbitDebloatReg 'HKCU:\Control Panel\Accessibility\ToggleKeys' 'Flags' '58' 'String')) }
        'USBPowerGuard' = @{ UsbSelectiveSuspend = $true }
        'GameBarBackgroundOff' = @{ Registry = @(
            (New-OrbitDebloatReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled' 0),
            (New-OrbitDebloatReg 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 0),
            (New-OrbitDebloatReg 'HKCU:\Software\Microsoft\GameBar' 'UseNexusForGameBarEnabled' 0)) }
        'OneDriveStartupOff' = @{ Registry = @((New-OrbitDebloatReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' 'OneDrive' $null -Remove)) }
        'AudioDuckingOff' = @{ Backup = 'audio-ducking'; Registry = @((New-OrbitDebloatReg 'HKCU:\Software\Microsoft\Multimedia\Audio' 'UserDuckingPreference' 3)) }
        'FileExtensionsOn' = @{ Backup = 'file-extensions'; Registry = @((New-OrbitDebloatReg $adv 'HideFileExt' 0)) }
        'DriverUpdatesOff' = @{ Backup = 'driver-updates'; Registry = @((New-OrbitDebloatReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' 'ExcludeWUDriversInQualityUpdate' 1)) }
        # Same backup as the "Prevent signed-in restarts" toggle, which records both values.
        'NoAutoRestart' = @{ Backup = 'no-auto-restart'; ExtraBackupValues = @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU|AUPowerManagement'); Registry = @(
            (New-OrbitDebloatReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' 'NoAutoRebootWithLoggedOnUsers' 1)) }
        # The options below cover the same ground as Chris Titus Tech's WinUtil (MIT licence).
        'WindowsAIOff' = @{ Registry = @(
            (New-OrbitDebloatReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' 'DisableAIDataAnalysis' 1),
            (New-OrbitDebloatReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' 'DisableClickToDo' 1),
            (New-OrbitDebloatReg 'HKLM:\SOFTWARE\Policies\WindowsNotepad' 'DisableAIFeatures' 1)) }
        'LocationOff' = @{ Registry = @((New-OrbitDebloatReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\LocationAndSensors' 'DisableLocation' 1)) }
        'OnlineSpeechOff' = @{ Registry = @((New-OrbitDebloatReg 'HKCU:\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy' 'HasAccepted' 0)) }
        'ExplorerAdsOff' = @{ Registry = @((New-OrbitDebloatReg $adv 'ShowSyncProviderNotifications' 0)) }
        'StartAccountPromptsOff' = @{ Registry = @((New-OrbitDebloatReg $adv 'Start_AccountNotifications' 0)) }
        'FolderDiscoveryOff' = @{ Registry = @((New-OrbitDebloatReg 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\Shell\Bags\AllFolders\Shell' 'FolderType' 'NotSpecified' 'String')) }
        'ClassicContextMenu' = @{ EmptyKey = @{ Root = 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}'; Sub = 'InprocServer32' } }
        'ExplorerHomeGalleryOff' = @{ Registry = @(
            (New-OrbitDebloatReg 'HKCU:\Software\Classes\CLSID\{f874310e-b6b7-47dc-bc84-b9e6b38f5903}' 'System.IsPinnedToNameSpaceTree' 0),
            (New-OrbitDebloatReg 'HKCU:\Software\Classes\CLSID\{e88865ea-0e1c-4e20-9aa6-edcd0212c87c}' 'System.IsPinnedToNameSpaceTree' 0)) }
        'CompatScanOff' = @{ Tasks = @(
            '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser',
            '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser Exp',
            '\Microsoft\Windows\Application Experience\ProgramDataUpdater') }
        'MapsUpdatesOff' = @{ Registry = @((New-OrbitDebloatReg 'HKLM:\SYSTEM\Maps' 'AutoUpdateEnabled' 0)) }
        'CompanionAppsOff' = @{ Registry = @((New-OrbitDebloatReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Device Metadata' 'PreventDeviceMetadataFromNetwork' 1)) }
        'NotificationPopupsOff' = @{ Registry = @((New-OrbitDebloatReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications' 'ToastEnabled' 0)) }
        'StorageSenseOff' = @{ Registry = @((New-OrbitDebloatReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy' '01' 0)) }
        'WpbtOff' = @{ Registry = @((New-OrbitDebloatReg 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' 'DisableWpbtExecution' 1)) }
        'DeviceInstallersOff' = @{ Registry = @((New-OrbitDebloatReg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Device Installer' 'DisableCoInstallers' 1)) }
        'ErrorReportingOff' = @{ Services = @('WerSvc'); Registry = @((New-OrbitDebloatReg 'HKLM:\SOFTWARE\Microsoft\Windows\Windows Error Reporting' 'Disabled' 1)) }
        'InsiderRetailOff' = @{ Services = @('wisvc', 'RetailDemo') }
        'SearchIndexingOff' = @{ Services = @('WSearch') }
        'HibernationOff' = @{ Hibernation = $true }
        'PrintSpoolerOff' = @{ Services = @('Spooler') }
        'FaxOff' = @{ Services = @('Fax') }
        'RemoteRegistryOff' = @{ Services = @('RemoteRegistry') }
        'RemoteAssistanceOff' = @{ Registry = @((New-OrbitDebloatReg 'HKLM:\SYSTEM\CurrentControlSet\Control\Remote Assistance' 'fAllowToGetHelp' 0)) }
        'SMBv1Off' = @{ Features = @('SMB1Protocol') }
        'XPSOff' = @{ Features = @('Printing-XPSServices-Features') }
        'SandboxOff' = @{ Features = @('Containers-DisposableClientVM') }
        'VirtualizationFeaturesOff' = @{ Features = @('Microsoft-Hyper-V-All', 'VirtualMachinePlatform', 'Microsoft-Windows-Subsystem-Linux') }
    }
}

function Get-OrbitDebloatAppliedPath {
    return (Join-Path (Split-Path (Get-OrbitSettingBackupPath -Name 'debloat-index') -Parent) 'debloat-applied.json')
}

function Get-OrbitDebloatApplied {
    $path = Get-OrbitDebloatAppliedPath
    if (!(Test-Path -LiteralPath $path)) { return @() }
    return @((Get-Content -LiteralPath $path -Raw | ConvertFrom-Json) | ForEach-Object { [string]$_ })
}

function Set-OrbitDebloatApplied {
    param([string[]]$Options)
    $path = Get-OrbitDebloatAppliedPath
    $unique = @($Options | Where-Object { $_ } | Sort-Object -Unique)
    if ($unique.Count -eq 0) { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue; return }
    ConvertTo-Json -InputObject $unique | Set-Content -LiteralPath $path -Encoding UTF8
}

function Get-OrbitOptionalFeatureSafe {
    # Get-WindowsOptionalFeature can throw (not just write an error) for a feature
    # name this Windows edition does not have; treat that as "not present".
    param([string]$Name)
    try { return Get-WindowsOptionalFeature -Online -FeatureName $Name -ErrorAction Stop } catch { return $null }
}

function Split-OrbitTaskPath {
    param([string]$FullName)
    $index = $FullName.LastIndexOf('\')
    return @{ Path = $FullName.Substring(0, $index + 1); Name = $FullName.Substring($index + 1) }
}

function Save-OrbitDebloatSystemBackup {
    param([string]$Option, $Definition)

    $file = Get-OrbitSettingBackupPath -Name "debloat-$Option-system"
    if (Test-Path -LiteralPath $file) { return }

    $services = foreach ($name in @($Definition.Services)) {
        if (!$name) { continue }
        $service = Get-Service -Name $name -ErrorAction SilentlyContinue
        if ($service) { [pscustomobject]@{ Name = $name; StartType = [string]$service.StartType; Running = ($service.Status -eq 'Running') } }
    }
    $tasks = foreach ($fullName in @($Definition.Tasks)) {
        if (!$fullName) { continue }
        $parts = Split-OrbitTaskPath $fullName
        $task = Get-ScheduledTask -TaskPath $parts.Path -TaskName $parts.Name -ErrorAction SilentlyContinue
        if ($task) { [pscustomobject]@{ FullName = $fullName; Enabled = ([string]$task.State -ne 'Disabled') } }
    }
    $features = foreach ($name in @($Definition.Features)) {
        if (!$name) { continue }
        $feature = Get-OrbitOptionalFeatureSafe $name
        if ($feature) { [pscustomobject]@{ Name = $name; Enabled = ([string]$feature.State -eq 'Enabled') } }
    }
    $hibernation = $null
    if ($Definition.Hibernation) {
        $power = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -ErrorAction SilentlyContinue
        $hibernation = [bool]($null -ne $power -and [int]$power.HibernateEnabled -eq 1)
    }

    # Some switches are just an empty key, so undoing them means removing the key again.
    # Record the topmost key that is missing now; nothing is recorded if it all exists.
    $newKey = $null
    if ($Definition.EmptyKey) {
        $full = Join-Path $Definition.EmptyKey.Root $Definition.EmptyKey.Sub
        if (!(Test-Path -LiteralPath $Definition.EmptyKey.Root)) { $newKey = [string]$Definition.EmptyKey.Root }
        elseif (!(Test-Path -LiteralPath $full)) { $newKey = $full }
    }

    [pscustomobject]@{
        Created = (Get-Date).ToString('o')
        NewKey = $newKey
        Services = @($services)
        Tasks = @($tasks)
        Features = @($features)
        HibernationEnabled = $hibernation
    } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $file -Encoding UTF8
}

function Invoke-OrbitDebloatOption {
    param([string]$Option, $Definition)

    $backupName = if ($Definition.Backup) { [string]$Definition.Backup } else { "debloat-$Option" }
    $registryValues = @(@($Definition.Registry) | Where-Object { $_ } | ForEach-Object { "$($_.Path)|$($_.Name)" })
    $registryValues += @($Definition.ExtraBackupValues | Where-Object { $_ })
    if ($registryValues.Count -gt 0) { Save-OrbitSettingBackup -Name $backupName -Values $registryValues }
    if ($Definition.Services -or $Definition.Tasks -or $Definition.Features -or $Definition.Hibernation -or $Definition.EmptyKey) {
        Save-OrbitDebloatSystemBackup -Option $Option -Definition $Definition
    }

    foreach ($entry in @($Definition.Registry)) {
        if (!$entry) { continue }
        if ($entry.Remove) {
            Remove-ItemProperty -LiteralPath $entry.Path -Name $entry.Name -ErrorAction SilentlyContinue
        }
        else {
            Confirm-OrbitRegKey -Path $entry.Path
            New-ItemProperty -LiteralPath $entry.Path -Name $entry.Name -Value $entry.Value -PropertyType $entry.Type -Force -ErrorAction Stop | Out-Null
        }
    }
    if ($Definition.EmptyKey) {
        $full = Join-Path $Definition.EmptyKey.Root $Definition.EmptyKey.Sub
        if (!(Test-Path -LiteralPath $full)) {
            Confirm-OrbitRegKey -Path $full
            Set-Item -LiteralPath $full -Value '' -ErrorAction Stop
        }
    }
    if ($Definition.UsbSelectiveSuspend) {
        $usb = '2a737441-1930-4402-8d77-b2bebba308a3'; $suspend = '48e6b7a6-50f5-4782-a5d4-53bb8f07e226'
        Enable-OrbitPowerSwitch 'debloat-usb' @((New-OrbitPowerValue $usb $suspend 0 'AC'), (New-OrbitPowerValue $usb $suspend 0 'DC'))
    }
    foreach ($name in @($Definition.Services)) {
        if (!$name -or !(Get-Service -Name $name -ErrorAction SilentlyContinue)) { continue }
        Stop-Service -Name $name -Force -ErrorAction SilentlyContinue
        Set-Service -Name $name -StartupType Disabled -ErrorAction Stop
    }
    foreach ($fullName in @($Definition.Tasks)) {
        if (!$fullName) { continue }
        $parts = Split-OrbitTaskPath $fullName
        if (Get-ScheduledTask -TaskPath $parts.Path -TaskName $parts.Name -ErrorAction SilentlyContinue) {
            Disable-ScheduledTask -TaskPath $parts.Path -TaskName $parts.Name -ErrorAction Stop | Out-Null
        }
    }
    foreach ($name in @($Definition.Features)) {
        if (!$name) { continue }
        $feature = Get-OrbitOptionalFeatureSafe $name
        if ($feature -and [string]$feature.State -eq 'Enabled') {
            Disable-WindowsOptionalFeature -Online -FeatureName $name -NoRestart -ErrorAction Stop | Out-Null
        }
    }
    if ($Definition.Hibernation) {
        & powercfg /hibernate off 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "powercfg could not turn hibernation off (exit code $LASTEXITCODE)." }
    }
}

function Invoke-OrbitDebloat {
    param([Parameter(Mandatory = $true)][string[]]$Options)

    $definitions = Get-OrbitDebloatDefinitions
    $applied = New-Object System.Collections.Generic.List[string]
    $failed = New-Object System.Collections.Generic.List[string]
    $recorded = @(Get-OrbitDebloatApplied)

    foreach ($option in $Options) {
        if (-not $definitions.Contains($option)) { $failed.Add("$option (unknown option)"); continue }
        try {
            Invoke-OrbitDebloatOption -Option $option -Definition $definitions[$option]
            $applied.Add($option)
        }
        catch { $failed.Add("$option ($($_.Exception.Message))") }
        finally {
            # Record the option even after a partial failure: its backup exists and
            # Restore must be able to undo whatever part of it was applied.
            $recorded += $option
        }
    }
    Set-OrbitDebloatApplied -Options $recorded
    Write-Log "Debloat applied: $($applied -join ', '); failed: $($failed -join '; ')"

    $restartNote = if (@($Options | Where-Object { $_ -in @('SMBv1Off','XPSOff','SandboxOff','VirtualizationFeaturesOff') }).Count -gt 0) { ' Restart Windows to finish removing optional features.' } else { ' Restart Explorer or sign out if a change does not appear immediately.' }
    if ($failed.Count -gt 0) {
        return "Failed - $($failed.Count) Debloat option(s) could not be fully applied: $($failed -join '; '). $($applied.Count) other option(s) were applied and can be restored.$restartNote"
    }
    return "Success - applied $($applied.Count) Debloat option(s). Each one saved your previous settings first, so Restore returns them exactly.$restartNote"
}

function Restore-OrbitDebloatOption {
    param([string]$Option, $Definition)

    $backupName = if ($Definition.Backup) { [string]$Definition.Backup } else { "debloat-$Option" }
    $restoredSomething = $false
    if ($Definition.UsbSelectiveSuspend) {
        $restoredSomething = Restore-OrbitPowerSwitch 'debloat-usb'
        $oldFile = Get-OrbitSettingBackupPath -Name $backupName
        if (!$restoredSomething -and (Test-Path -LiteralPath $oldFile)) {
            # Backup from an older build: its registry values cannot be written back, so use the Windows default (on).
            foreach ($verb in '/setacvalueindex', '/setdcvalueindex') { & powercfg $verb SCHEME_CURRENT 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 1 2>$null | Out-Null }
            & powercfg /setactive SCHEME_CURRENT 2>$null | Out-Null
            Remove-Item -LiteralPath $oldFile -Force
            $restoredSomething = $true
        }
    }
    if (Restore-OrbitSettingBackup -Name $backupName) { $restoredSomething = $true }

    $systemFile = Get-OrbitSettingBackupPath -Name "debloat-$Option-system"
    if (Test-Path -LiteralPath $systemFile) {
        $saved = Get-Content -LiteralPath $systemFile -Raw | ConvertFrom-Json
        if ($Definition.EmptyKey -and $saved.NewKey) {
            $full = Join-Path $Definition.EmptyKey.Root $Definition.EmptyKey.Sub
            # Only ever remove a key this option itself created.
            if ([string]$saved.NewKey -in @([string]$Definition.EmptyKey.Root, $full) -and (Test-Path -LiteralPath $saved.NewKey)) {
                Remove-Item -LiteralPath $saved.NewKey -Recurse -Force -ErrorAction Stop
            }
        }
        foreach ($service in @($saved.Services)) {
            if (!$service -or !(Get-Service -Name $service.Name -ErrorAction SilentlyContinue)) { continue }
            if ([string]$service.StartType -in @('Automatic', 'Manual', 'Disabled')) {
                Set-Service -Name $service.Name -StartupType ([string]$service.StartType) -ErrorAction Stop
            }
            if ([bool]$service.Running) { Start-Service -Name $service.Name -ErrorAction SilentlyContinue }
        }
        foreach ($task in @($saved.Tasks)) {
            if (!$task -or -not [bool]$task.Enabled) { continue }
            $parts = Split-OrbitTaskPath ([string]$task.FullName)
            if (Get-ScheduledTask -TaskPath $parts.Path -TaskName $parts.Name -ErrorAction SilentlyContinue) {
                Enable-ScheduledTask -TaskPath $parts.Path -TaskName $parts.Name -ErrorAction Stop | Out-Null
            }
        }
        foreach ($feature in @($saved.Features)) {
            if (!$feature -or -not [bool]$feature.Enabled) { continue }
            $current = Get-OrbitOptionalFeatureSafe ([string]$feature.Name)
            if ($current -and [string]$current.State -ne 'Enabled') {
                Enable-WindowsOptionalFeature -Online -FeatureName $feature.Name -All -NoRestart -ErrorAction Stop | Out-Null
            }
        }
        if ($null -ne $saved.HibernationEnabled -and [bool]$saved.HibernationEnabled) {
            & powercfg /hibernate on 2>$null | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "powercfg could not turn hibernation back on (exit code $LASTEXITCODE)." }
        }
        Remove-Item -LiteralPath $systemFile -Force -ErrorAction Stop
        $restoredSomething = $true
    }
    return $restoredSomething
}

function Restore-OrbitDebloat {
    $definitions = Get-OrbitDebloatDefinitions
    $recorded = @(Get-OrbitDebloatApplied)

    if ($recorded.Count -eq 0) {
        # Nothing applied by this version. Older builds wrote Debloat changes without
        # backups, so fall back to the Windows defaults those builds used to restore.
        Restore-OrbitDebloatLegacyDefaults
        return 'Success - no saved Debloat backups were found (changes from older Orbit builds have none), so Windows defaults were applied for the settings older builds changed. Optional Windows features may need re-enabling in Windows Features.'
    }

    $restored = New-Object System.Collections.Generic.List[string]
    $failed = New-Object System.Collections.Generic.List[string]
    $remaining = New-Object System.Collections.Generic.List[string]
    foreach ($option in $recorded) {
        if (-not $definitions.Contains($option)) { continue }
        try {
            if (Restore-OrbitDebloatOption -Option $option -Definition $definitions[$option]) { $restored.Add($option) }
        }
        catch {
            $failed.Add("$option ($($_.Exception.Message))")
            $remaining.Add($option)
        }
    }
    Set-OrbitDebloatApplied -Options $remaining
    Write-Log "Debloat restored: $($restored -join ', '); failed: $($failed -join '; ')"

    if ($failed.Count -gt 0) {
        return "Failed - $($failed.Count) Debloat option(s) could not be restored: $($failed -join '; '). $($restored.Count) other option(s) were restored. You can try Restore again."
    }
    return "Success - restored $($restored.Count) Debloat option(s) to your previous settings. Restart Windows if optional features or hibernation were changed."
}

function Restore-OrbitDebloatLegacyDefaults {
    # Windows defaults for the values older Orbit builds changed without backups.
    function Set-LegacyDword { param([string]$Path, [string]$Name, [int]$Value) Confirm-OrbitRegKey -Path $Path; New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType DWord -Force | Out-Null }
    function Enable-LegacyService { param([string]$Name, [string]$Startup = 'Manual') if (Get-Service -Name $Name -ErrorAction SilentlyContinue) { Set-Service -Name $Name -StartupType $Startup -ErrorAction SilentlyContinue } }
    $adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    Set-LegacyDword 'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 0
    Set-LegacyDword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 0
    Set-LegacyDword 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests' 1
    Set-LegacyDword $adv 'TaskbarDa' 1
    Set-LegacyDword $adv 'TaskbarMn' 1
    Set-LegacyDword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableWindowsConsumerFeatures' 0
    Set-LegacyDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' 'Enabled' 1
    Set-LegacyDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'BingSearchEnabled' 1
    Set-LegacyDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'CortanaConsent' 1
    Set-LegacyDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' 'TailoredExperiencesWithDiagnosticDataEnabled' 1
    Set-LegacyDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' 'SubscribedContent-338393Enabled' 1
    Set-LegacyDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' 'ScoobeSystemSettingEnabled' 1
    Set-LegacyDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings' 'IsDynamicSearchBoxEnabled' 1
    Set-LegacyDword $adv 'Start_TrackProgs' 1
    Set-LegacyDword 'HKCU:\Control Panel\International\User Profile' 'HttpAcceptLanguageOptOut' 0
    Set-LegacyDword $adv 'HideFileExt' 1
    # Absent value = Windows default (reduce other sounds by 80%); 0 would mean "mute all other sounds".
    Remove-ItemProperty 'HKCU:\Software\Microsoft\Multimedia\Audio' 'UserDuckingPreference' -ErrorAction SilentlyContinue
    Remove-ItemProperty 'HKCU:\Software\Microsoft\Siuf\Rules' 'NumberOfSIUFInPeriod' -ErrorAction SilentlyContinue
    Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'DoNotShowFeedbackNotifications' -ErrorAction SilentlyContinue
    Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search' 'EnableDynamicContentInWSB' -ErrorAction SilentlyContinue
    Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings' 'NOC_GLOBAL_SETTING_ALLOW_TOASTS_ABOVE_LOCK' -ErrorAction SilentlyContinue
    Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' 'ExcludeWUDriversInQualityUpdate' -ErrorAction SilentlyContinue
    Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' 'NoAutoRebootWithLoggedOnUsers' -ErrorAction SilentlyContinue
    Set-LegacyDword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization' 'DODownloadMode' 1
    Set-LegacyDword 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config' 'DODownloadMode' 1
    Enable-LegacyService 'Spooler' 'Automatic'
    Enable-LegacyService 'SysMain' 'Automatic'
    Enable-LegacyService 'Fax' 'Manual'
}
