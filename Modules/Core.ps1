# =====================================================
# Core.ps1
# =====================================================

function Show-Banner {
    Clear-Host
    Write-Host ""
    Write-Host "=============================================================" -ForegroundColor Cyan
    Write-Host "                 Orbit Tune 0.23.3.83" -ForegroundColor Green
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

# Per-account backups live in the admin-only ProgramData folder. Older builds kept them in
# %LOCALAPPDATA%, which any program the user runs can edit; they are moved over once.
function Get-OrbitUserBackupDir {
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $dir = Join-Path $env:ProgramData "Orbit Tune\Backups\Users\$sid"
    $marker = Join-Path $dir '.moved-from-user-folder'
    if ((Test-Path -LiteralPath $dir) -and (Test-Path -LiteralPath $marker)) { return $dir }

    # Several scripts start at once when the app opens; only one moves the old backups.
    $lock = New-Object System.Threading.Mutex($false, "Global\OrbitTuneBackupMove-$sid")
    $owned = $false
    try {
        try { $owned = $lock.WaitOne(30000) } catch [System.Threading.AbandonedMutexException] { $owned = $true }
        New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop | Out-Null
        if (!(Test-Path -LiteralPath $marker)) {
            $ok = $true
            foreach ($old in @((Join-Path $env:LOCALAPPDATA 'Orbit Tune\Backups'), (Join-Path $env:LOCALAPPDATA 'Orbit Tune\Game Profiles'))) {
                if (!(Test-Path -LiteralPath $old)) { continue }
                $target = if ($old -like '*Game Profiles') { Join-Path $dir 'Game Profiles' } else { $dir }
                foreach ($file in Get-ChildItem -LiteralPath $old -File -Recurse -Force) {
                    try {
                        $dest = Join-Path $target $file.FullName.Substring($old.Length).TrimStart('\')
                        if (Test-Path -LiteralPath $dest) { continue }   # never replace a newer backup
                        New-Item -ItemType Directory -Path (Split-Path $dest) -Force | Out-Null
                        Copy-Item -LiteralPath $file.FullName -Destination $dest -ErrorAction Stop
                    }
                    catch { $ok = $false; Write-Log "Could not move backup $($file.FullName): $($_.Exception.Message)" 'WARN' }
                }
                if ($ok) { Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue }
            }
            # Written only once everything has moved, so an interrupted move is retried next time.
            if ($ok) { Set-Content -LiteralPath $marker -Value (Get-Date).ToString('o') -Encoding ASCII -ErrorAction Stop }
        }
    }
    catch { Write-Log "Could not finish moving old backups: $($_.Exception.Message)" 'WARN' }   # retried next time
    finally { if ($owned) { $lock.ReleaseMutex() }; $lock.Dispose() }
    $dir
}

function Get-OrbitSettingBackupPath {
    param([Parameter(Mandatory = $true)][string]$Name)
    $directory = Join-Path (Get-OrbitUserBackupDir) 'Settings'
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

# Windows reads these registry values only at sign-in. This tells the running session about them,
# so a switch works straight away. Names are the backup names used by each switch.
$script:OrbitLiveSettings = @('mouse-acceleration','input-responsiveness','menu-delay','keyboard-repeat','minimise-animations','sticky-key-prompts','taskbar-animations','transparency','aero-peek','file-extensions','hidden-files','explorer-full-path')

function Update-OrbitLiveSetting {
    param([string]$Name)
    if ($script:OrbitLiveSettings -notcontains $Name) { return }
    try {
        if (!('OrbitLive' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class OrbitLive {
    [DllImport("user32.dll", SetLastError = true)] static extern bool SystemParametersInfo(uint action, uint param, IntPtr data, uint save);
    [DllImport("user32.dll", SetLastError = true)] static extern bool SystemParametersInfo(uint action, uint param, int[] data, uint save);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessageTimeout(IntPtr window, uint message, IntPtr w, string l, uint flags, uint timeout, out IntPtr result);
    [DllImport("shell32.dll")] static extern void SHChangeNotify(int id, uint flags, IntPtr a, IntPtr b);
    const uint Announce = 2;
    public static bool Number(uint action, uint value) { return SystemParametersInfo(action, value, IntPtr.Zero, Announce); }
    public static bool Numbers(uint action, uint param, int[] data) { return SystemParametersInfo(action, param, data, Announce); }
    // Sticky, Filter and Toggle Keys: read the whole structure, change only its flags.
    public static bool Flags(uint get, uint set, int count, int flags) {
        int[] data = new int[count]; data[0] = count * 4;
        if (!SystemParametersInfo(get, (uint)data[0], data, 0)) return false;
        data[1] = flags;
        return SystemParametersInfo(set, (uint)data[0], data, Announce);
    }
    public static void Broadcast(string area) { IntPtr r; SendMessageTimeout((IntPtr)0xffff, 0x1A, IntPtr.Zero, area, 2, 500, out r); }
    public static void RefreshExplorer() { SHChangeNotify(0x08000000, 0, IntPtr.Zero, IntPtr.Zero); }
}
'@
        }
        $read = {
            param($Path, $ValueName, $Default)
            $value = (Get-ItemProperty -LiteralPath "HKCU:\Control Panel\$Path" -Name $ValueName -ErrorAction SilentlyContinue).$ValueName
            $number = 0
            if ([int]::TryParse([string]$value, [ref]$number) -and $number -ge 0) { $number } else { $Default }
        }
        switch ($Name) {
            'mouse-acceleration' { [void][OrbitLive]::Numbers(4, 0, [int[]]@((& $read 'Mouse' 'MouseThreshold1' 6), (& $read 'Mouse' 'MouseThreshold2' 10), (& $read 'Mouse' 'MouseSpeed' 1))) }
            'input-responsiveness' { [void][OrbitLive]::Number(0x67, (& $read 'Mouse' 'MouseHoverTime' 400)) }
            'menu-delay' { [void][OrbitLive]::Number(0x6B, (& $read 'Desktop' 'MenuShowDelay' 400)) }
            'keyboard-repeat' { [void][OrbitLive]::Number(0x0B, (& $read 'Keyboard' 'KeyboardSpeed' 31)) }
            'minimise-animations' { [void][OrbitLive]::Numbers(0x49, 8, [int[]]@(8, (& $read 'Desktop\WindowMetrics' 'MinAnimate' 1))) }
            'sticky-key-prompts' {
                [void][OrbitLive]::Flags(0x3A, 0x3B, 2, (& $read 'Accessibility\StickyKeys' 'Flags' 510))
                [void][OrbitLive]::Flags(0x32, 0x33, 6, (& $read 'Accessibility\Keyboard Response' 'Flags' 126))
                [void][OrbitLive]::Flags(0x34, 0x35, 2, (& $read 'Accessibility\ToggleKeys' 'Flags' 62))
            }
            'transparency' { [OrbitLive]::Broadcast('ImmersiveColorSet') }
            default { [OrbitLive]::Broadcast('TraySettings'); [OrbitLive]::RefreshExplorer() }
        }
    }
    catch { Write-Log "Could not apply '$Name' to the running session: $($_.Exception.Message)" 'WARN' }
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
        Update-OrbitLiveSetting $Name
        Write-Log "Restored exact pre-Orbit state for $Label"
        return "Success - your previous $Label setting was restored."
    }
    if ($OnlyIfBackedUp -or $null -eq $Fallback) {
        return "Skipped - Orbit Tune has no saved $Label backup, so it was left unchanged."
    }
    & $Fallback | Out-Null
    Update-OrbitLiveSetting $Name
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
