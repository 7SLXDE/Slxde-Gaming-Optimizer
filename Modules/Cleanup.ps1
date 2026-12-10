# =====================================================
# Cleanup.ps1
# Cleanup / Health Check
# =====================================================

function Clear-ShaderCaches {
    try {
        Write-Log "Clearing shader caches"

        $Paths = @(
            "$env:LOCALAPPDATA\D3DSCache\*",
            "$env:LOCALAPPDATA\NVIDIA\DXCache\*",
            "$env:LOCALAPPDATA\NVIDIA\GLCache\*",
            "$env:ProgramData\NVIDIA Corporation\NV_Cache\*",
            "$env:LOCALAPPDATA\AMD\DxCache\*",
            "$env:LOCALAPPDATA\AMD\GLCache\*"
        )

        foreach ($Path in $Paths) {
            Remove-Item $Path -Recurse -Force -ErrorAction SilentlyContinue
        }

        return "Success"
    }
    catch {
        Write-Log "Failed clearing shader caches: $($_.Exception.Message)" "ERROR"
        return "Failed"
    }
}

function Start-DiskCleanup {
    try {
        Start-Process cleanmgr.exe
        Write-Log "Disk Cleanup launched"
        return "Opened"
    }
    catch {
        Write-Log "Failed launching Disk Cleanup: $($_.Exception.Message)" "ERROR"
        return "Failed"
    }
}

