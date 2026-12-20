# Creates Orbit Tune's update-signing keys. Run once, on Sam's PC only.
#  - Main key: kept in Windows' key storage for this account and cannot be exported.
#  - Backup key: written to a file to move onto a USB stick (then delete it from this PC).
# Prints both public keys for UpdateService.cs. Nothing secret goes in the repo.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Core
$name = 'Orbit Tune Release Signing'
if ([System.Security.Cryptography.CngKey]::Exists($name)) { throw "The key '$name' already exists. Not replacing it." }

function Get-PublicText([System.Security.Cryptography.CngKey]$key) {
    $blob = $key.Export([System.Security.Cryptography.CngKeyBlobFormat]::EccPublicBlob)   # 8-byte header, X(32), Y(32)
    [Convert]::ToBase64String($blob[8..71])
}

$p = New-Object System.Security.Cryptography.CngKeyCreationParameters
$p.ExportPolicy = [System.Security.Cryptography.CngExportPolicies]::None
$p.KeyCreationOptions = [System.Security.Cryptography.CngKeyCreationOptions]::None
$main = [System.Security.Cryptography.CngKey]::Create([System.Security.Cryptography.CngAlgorithm]::ECDsaP256, $name, $p)

$b = New-Object System.Security.Cryptography.CngKeyCreationParameters
$b.ExportPolicy = [System.Security.Cryptography.CngExportPolicies]::AllowPlaintextExport
$backup = [System.Security.Cryptography.CngKey]::Create([System.Security.Cryptography.CngAlgorithm]::ECDsaP256, $null, $b)
$file = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Orbit Tune BACKUP signing key - move to USB.p8'
[IO.File]::WriteAllBytes($file, $backup.Export([System.Security.Cryptography.CngKeyBlobFormat]::Pkcs8PrivateBlob))

"MAIN=$(Get-PublicText $main)"
"BACKUP=$(Get-PublicText $backup)"
"BACKUPFILE=$file"
