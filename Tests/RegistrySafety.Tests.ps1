# Static safety checks for the PowerShell modules. Run with:
#   powershell -NoProfile -ExecutionPolicy Bypass -File Tests\RegistrySafety.Tests.ps1
$ErrorActionPreference = 'Stop'
$moduleDir = Join-Path $PSScriptRoot '..\Modules'
$failures = New-Object System.Collections.Generic.List[string]
$script:definitions = @()

foreach ($file in Get-ChildItem -LiteralPath $moduleDir -Filter '*.ps1') {
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)
    foreach ($e in $errors) { $failures.Add("$($file.Name):$($e.Extent.StartLineNumber) parse error: $($e.Message)") }

    # New-Item -Force on an existing registry key deletes every value in it. Any
    # registry New-Item must be inside Confirm-OrbitRegKey or an explicit Test-Path guard.
    $lines = Get-Content -LiteralPath $file.FullName
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if ($line -notmatch '\bNew-Item\b' -or $line -match 'New-ItemProperty' -or $line -match '-ItemType\s+(Directory|File)') { continue }
        $context = ($lines[[Math]::Max(0, $i - 2)..$i]) -join "`n"
        $insideHelper = $false
        for ($j = $i; $j -ge [Math]::Max(0, $i - 10); $j--) { if ($lines[$j] -match '^function Confirm-OrbitRegKey') { $insideHelper = $true; break } }
        if (-not $insideHelper -and $context -notmatch 'Test-Path') {
            $failures.Add("$($file.Name):$($i + 1) unguarded New-Item (use Confirm-OrbitRegKey): $($line.Trim())")
        }
    }

    # Each function name must be defined once across all modules; the GUI dot-sources
    # every module, so a duplicate silently replaces the earlier definition.
    foreach ($fn in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
        $script:definitions += ,@($fn.Name, $file.Name)
    }
}

$known = @{ 'Open-GuiAdvancedDisplaySettings' = $true }  # pre-existing, identical behaviour
$byName = @{}
foreach ($d in $script:definitions) { if (-not $byName.ContainsKey($d[0])) { $byName[$d[0]] = @() }; $byName[$d[0]] += $d[1] }
foreach ($name in $byName.Keys) {
    if ($byName[$name].Count -gt 1 -and -not $known.ContainsKey($name)) {
        $failures.Add("Function $name is defined in more than one module: $($byName[$name] -join ', ')")
    }
}

if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Host "FAIL $_" -ForegroundColor Red }
    throw "$($failures.Count) registry-safety check(s) failed."
}
Write-Host 'Registry safety checks passed.' -ForegroundColor Green
