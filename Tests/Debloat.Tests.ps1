# Applies and restores every registry-based Debloat option inside a throwaway registry
# key. Services, tasks and Windows features are mocked, so this PC is never changed.
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..'
. (Join-Path $root 'Modules\Core.ps1')
. (Join-Path $root 'Modules\Debloat.ps1')
function Write-Log { param($Message) }
function Check($Condition, $Message) { if (!$Condition) { throw $Message } }

# The interface, the allow-list and the engine must offer the same options.
$defs = Get-OrbitDebloatDefinitions
$js = [IO.File]::ReadAllText((Join-Path $root 'Gui\SlxdeOptimizer.App\Web\app.js'))
$cs = [IO.File]::ReadAllText((Join-Path $root 'Gui\SlxdeOptimizer.App\WebMainWindow.xaml.cs'))
$jsBlock = [regex]::Match($js, '(?s)const debloatOptions = \[(.*?)\r?\n\];').Groups[1].Value
$jsKeys = @([regex]::Matches($jsBlock, "(?m)^ \['(?:safe|gaming|advanced)','(\w+)'") | ForEach-Object { $_.Groups[1].Value })
$csBlock = [regex]::Match($cs, '(?s)AllowedDebloatOptions = new.*?\{(.*?)\};').Groups[1].Value
$csKeys = @([regex]::Matches($csBlock, '"(\w+)"') | ForEach-Object { $_.Groups[1].Value })
Check (!(Compare-Object $jsKeys @($defs.Keys))) 'Interface and engine options differ'
Check (!(Compare-Object $csKeys @($defs.Keys))) 'Allow-list and engine options differ'
Write-Output "PASS $($jsKeys.Count) options match in the interface, allow-list and engine"

$id = 'OrbitTuneTest-' + [guid]::NewGuid().ToString('N')
$sandbox = "HKCU:\Software\$id"
$oldLocal = $env:LOCALAPPDATA
$env:LOCALAPPDATA = Join-Path ([IO.Path]::GetTempPath()) $id
$oldProgramData = $env:ProgramData
$env:ProgramData = Join-Path $env:LOCALAPPDATA 'ProgramData'
function Snapshot {
    $out = foreach ($key in @(Get-ChildItem -LiteralPath $sandbox -Recurse -ErrorAction SilentlyContinue)) {
        foreach ($name in $key.GetValueNames()) { "$($key.Name)|$name|$($key.GetValueKind($name))|$($key.GetValue($name))" }
    }
    return (@($out | Sort-Object) -join "`n")
}
$script:svc = @{}; $script:tsk = @{}
function Get-Service { param($Name) if ($script:svc.ContainsKey($Name)) { [pscustomobject]$script:svc[$Name] } }
function Set-Service { param($Name, $StartupType) $script:svc[$Name].StartType = $StartupType }
function Stop-Service { param($Name, [switch]$Force) $script:svc[$Name].Status = 'Stopped' }
function Start-Service { param($Name) $script:svc[$Name].Status = 'Running' }
function Get-ScheduledTask { param($TaskPath, $TaskName) if ($script:tsk.ContainsKey("$TaskPath$TaskName")) { [pscustomobject]@{ State = $script:tsk["$TaskPath$TaskName"] } } }
function Disable-ScheduledTask { param($TaskPath, $TaskName) $script:tsk["$TaskPath$TaskName"] = 'Disabled' }
function Enable-ScheduledTask { param($TaskPath, $TaskName) $script:tsk["$TaskPath$TaskName"] = 'Ready' }
try {
    New-Item -Path $sandbox -ItemType Directory | Out-Null
    foreach ($seed in @($false, $true)) {
        foreach ($name in @($defs.Keys)) {
            $d = $defs[$name]
            if ($d.Features -or $d.Hibernation -or $d.UsbSelectiveSuspend) { continue }
            $t = @{} + $d; $t.Remove('Backup')
            $t.Registry = @(@($d.Registry) | Where-Object { $_ } | ForEach-Object { $e = @{} + $_; $e.Path = $e.Path -replace '^HK(LM|CU):', "$sandbox\`$1"; $e })
            if ($d.ExtraBackupValues) { $t.ExtraBackupValues = @($d.ExtraBackupValues | ForEach-Object { $_ -replace '^HK(LM|CU):', "$sandbox\`$1" }) }
            if ($d.EmptyKey) { $t.EmptyKey = @{ Root = ($d.EmptyKey.Root -replace '^HKCU:', "$sandbox\CU"); Sub = $d.EmptyKey.Sub } }
            foreach ($s in @($d.Services)) { if ($s) { $script:svc[$s] = @{ Name = $s; StartType = 'Automatic'; Status = 'Running' } } }
            foreach ($s in @($d.Tasks)) { if ($s) { $script:tsk[$s] = 'Ready' } }
            if ($seed) {
                # A PC where the settings already have other values, next to unrelated ones.
                foreach ($e in $t.Registry) {
                    Confirm-OrbitRegKey $e.Path
                    $other = if ($e.Type -eq 'String') { 'before' } else { 7 }
                    New-ItemProperty -LiteralPath $e.Path -Name $e.Name -Value $other -PropertyType $e.Type -Force | Out-Null
                    New-ItemProperty -LiteralPath $e.Path -Name 'Neighbour' -Value 'keep' -PropertyType String -Force | Out-Null
                }
                if ($t.EmptyKey) { Confirm-OrbitRegKey (Join-Path $t.EmptyKey.Root $t.EmptyKey.Sub) }
            }
            $before = Snapshot
            Invoke-OrbitDebloatOption -Option $name -Definition $t
            foreach ($e in $t.Registry) {
                $value = (Get-Item -LiteralPath $e.Path -ErrorAction SilentlyContinue)
                $value = if ($value) { $value.GetValue($e.Name) }
                if ($e.Remove) { Check ($null -eq $value) "$name did not remove $($e.Name)" } else { Check ([string]$value -eq [string]$e.Value) "$name did not set $($e.Name)" }
            }
            if ($t.EmptyKey) { Check ((Get-Item -LiteralPath (Join-Path $t.EmptyKey.Root $t.EmptyKey.Sub)).GetValue('', 'unset') -eq $(if ($seed) { 'unset' } else { '' })) "$name key is wrong" }
            foreach ($s in @($d.Services)) { if ($s) { Check ($script:svc[$s].StartType -eq 'Disabled' -and $script:svc[$s].Status -eq 'Stopped') "$name left $s on" } }
            foreach ($s in @($d.Tasks)) { if ($s) { Check ($script:tsk[$s] -eq 'Disabled') "$name left $s on" } }
            # Applying twice must not overwrite the saved originals.
            Invoke-OrbitDebloatOption -Option $name -Definition $t
            Check (Restore-OrbitDebloatOption -Option $name -Definition $t) "$name had nothing to restore"
            Check ((Snapshot) -eq $before) "$name was not restored exactly"
            if ($t.EmptyKey) { Check ((Test-Path -LiteralPath $t.EmptyKey.Root) -eq $seed) "$name left or removed the wrong key" }
            foreach ($s in @($d.Services)) { if ($s) { Check ($script:svc[$s].StartType -eq 'Automatic' -and $script:svc[$s].Status -eq 'Running') "$name did not restore $s" } }
            foreach ($s in @($d.Tasks)) { if ($s) { Check ($script:tsk[$s] -eq 'Ready') "$name did not restore $s" } }
        }
        Write-Output "PASS apply twice and exact restore ($(if ($seed) { 'settings already customised' } else { 'clean PC' }))"
    }
}
finally {
    if ($id -like 'OrbitTuneTest-*') {
        Remove-Item -LiteralPath $sandbox -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $env:LOCALAPPDATA -Recurse -Force -ErrorAction SilentlyContinue
    }
    $env:LOCALAPPDATA = $oldLocal
    $env:ProgramData = $oldProgramData
}
