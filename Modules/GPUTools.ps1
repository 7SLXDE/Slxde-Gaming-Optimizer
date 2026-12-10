# =====================================================
# GPUTools.ps1
# GPU settings shortcuts / helpers
# =====================================================

function Open-AMDShaderCacheFolder {
    $Candidates = @(
        "$env:LOCALAPPDATA\AMD\DxCache",
        "$env:LOCALAPPDATA\AMD\GLCache"
    )

    foreach ($Path in $Candidates) {
        if (Test-Path $Path) {
            Start-Process explorer.exe $Path
            Write-Log "Opened AMD shader cache folder: $Path"
            return "Opened"
        }
    }

    return "Not Found"
}

function Open-NvidiaShaderCacheFolder {
    $Candidates = @(
        "$env:LOCALAPPDATA\NVIDIA\DXCache",
        "$env:LOCALAPPDATA\NVIDIA\GLCache",
        "$env:ProgramData\NVIDIA Corporation\NV_Cache"
    )

    foreach ($Path in $Candidates) {
        if (Test-Path $Path) {
            Start-Process explorer.exe $Path
            Write-Log "Opened NVIDIA shader cache folder: $Path"
            return "Opened"
        }
    }

    return "Not Found"
}

