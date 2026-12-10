# =====================================================
# Core.ps1
# =====================================================

function Show-Banner {
    Clear-Host
    Write-Host ""
    Write-Host "=============================================================" -ForegroundColor Cyan
    Write-Host "                 Orbit Tune 0.23.3.78" -ForegroundColor Green
    Write-Host "=============================================================" -ForegroundColor Cyan
    Write-Host ""
}

function Confirm-OrbitRegKey {
    # Creates a registry key only when it is missing. Never use `New-Item -Force`
    # on an existing registry key: in Windows PowerShell it deletes and recreates
    # the key, wiping every other value stored in it.
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -Force | Out-Null
    }
}

# -----------------------------------------------------
# Exact setting backups
# Every apply action records the pre-Orbit value once (re-applying never
# overwrites it). Restore puts back exactly that value, or removes the value
# if it did not exist before. Values are given as 'RegistryPath|ValueName'.
# -----------------------------------------------------

function Get-OrbitSettingBackupPath {
    param([Parameter(Mandatory = $true)][string]$Name)
    $directory = Join-Path $env:LOCALAPPDATA 'Orbit Tune\Backups\Settings'
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
    return (Join-Path $directory "$Name.json")
}

function Test-OrbitSettingBackup {
    param([Parameter(Mandatory = $true)][string]$Name)
    return (Test-Path -LiteralPath (Get-OrbitSettingBackupPath -Name $Name))
}

function Save-OrbitSettingBackup {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string[]]$Values
    )

    $file = Get-OrbitSettingBackupPath -Name $Name
    if (Test-Path -LiteralPath $file) { return }

    $states = foreach ($entry in $Values) {
        $separator = $entry.IndexOf('|')
        if ($separator -lt 1) { throw "Invalid backup entry '$entry'." }
        $path = $entry.Substring(0, $separator)
        $valueName = $entry.Substring($separator + 1)
        $key = Get-Item -LiteralPath $path -ErrorAction SilentlyContinue
        $exists = [bool]($null -ne $key -and ($key.GetValueNames() -contains $valueName))
        [pscustomobject]@{
            Path = $path
            Name = $valueName
            Existed = $exists
            Kind = if ($exists) { [string]$key.GetValueKind($valueName) } else { $null }
            Value = if ($exists) { $key.GetValue($valueName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) } else { $null }
        }
    }

    [pscustomobject]@{
        Created = (Get-Date).ToString('o')
        Values = @($states)
    } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $file -Encoding UTF8
}

function Restore-OrbitSettingBackup {
    param([Parameter(Mandatory = $true)][string]$Name)

    $file = Get-OrbitSettingBackupPath -Name $Name
    if (!(Test-Path -LiteralPath $file)) { return $false }

    $backup = Get-Content -LiteralPath $file -Raw -ErrorAction Stop | ConvertFrom-Json
    foreach ($state in @($backup.Values)) {
        $path = [string]$state.Path
        $valueName = [string]$state.Name
        if ([bool]$state.Existed) {
            Confirm-OrbitRegKey -Path $path
            $kind = [string]$state.Kind
            $value = $state.Value
            if ($kind -eq 'Binary') { $value = [byte[]]@($state.Value) }
            elseif ($kind -eq 'MultiString') { $value = [string[]]@($state.Value) }
            elseif ($null -eq $value -and ($kind -eq 'String' -or $kind -eq 'ExpandString')) { $value = '' }
            New-ItemProperty -LiteralPath $path -Name $valueName -Value $value -PropertyType $kind -Force -ErrorAction Stop | Out-Null
        }
        else {
            Remove-ItemProperty -LiteralPath $path -Name $valueName -ErrorAction SilentlyContinue
        }
    }

    Remove-Item -LiteralPath $file -Force -ErrorAction Stop
    return $true
}

function Invoke-OrbitSettingRestore {
    # Restores the saved pre-Orbit state. When no backup exists (for example the
    # setting was changed by an older build), an individual restore applies the
    # Windows default via $Fallback, while a bulk restore (-OnlyIfBackedUp)
    # leaves the setting alone because Orbit has no record of changing it.
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$Label,
        [scriptblock]$Fallback,
        [switch]$OnlyIfBackedUp
    )

    if (Restore-OrbitSettingBackup -Name $Name) {
        Write-Log "Restored exact pre-Orbit state for $Label"
        return "Success - your previous $Label setting was restored."
    }
    if ($OnlyIfBackedUp -or $null -eq $Fallback) {
        return "Skipped - Orbit Tune has no saved $Label backup, so it was left unchanged."
    }
    & $Fallback | Out-Null
    Write-Log "No backup for $Label; applied Windows default"
    return "Success - there was no saved Orbit backup for $Label (it may predate this version), so the Windows default was applied."
}

function Test-Administrator {
    $CurrentUser = New-Object Security.Principal.WindowsPrincipal(
        [Security.Principal.WindowsIdentity]::GetCurrent()
    )
    return $CurrentUser.IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator
    )
}

function Assert-Admin {
    if (!(Test-Administrator)) {
        Write-Host "This action needs Administrator rights." -ForegroundColor Red
        Write-Host "Run PowerShell as Administrator and try again." -ForegroundColor Yellow
        return $false
    }
    return $true
}


function Confirm-Action {
    param(
        [string]$Message = "Are you sure?"
    )

    Write-Host ""
    Write-Host $Message -ForegroundColor Yellow
    $Answer = Read-Host "Type Y to continue"

    if ($Answer.ToUpper() -eq "Y") {
        return $true
    }

    Write-Host "Cancelled." -ForegroundColor Yellow
    return $false
}
