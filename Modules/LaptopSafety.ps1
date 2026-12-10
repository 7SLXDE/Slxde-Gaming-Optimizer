# =====================================================
# LaptopSafety.ps1
# Laptop / cooling safety warnings
# =====================================================

function Test-IsLaptop {
    try {
        $Chassis = Get-CimInstance -ClassName Win32_SystemEnclosure -ErrorAction SilentlyContinue
        $Types = @($Chassis.ChassisTypes)

        # Common laptop/mobile chassis values:
        # 8 Portable, 9 Laptop, 10 Notebook, 14 Sub Notebook, 30 Tablet, 31 Convertible, 32 Detachable
        foreach ($Type in $Types) {
            if ($Type -in @(8,9,10,14,30,31,32)) {
                return $true
            }
        }

        $Battery = Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue
        if ($Battery) { return $true }

        return $false
    }
    catch {
        return $false
    }
}

