# Signs a release installer with the main key (or the backup key file with -BackupKey).
# Writes <installer>.sig next to it; upload that file to the GitHub release.
# Signed text: "OrbitTune-update|<version>|<sha256 of installer, lowercase hex>"
param(
    [Parameter(Mandatory)][string]$Installer,
    [Parameter(Mandatory)][string]$Version,
    [string]$BackupKey
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Core
$sha = (Get-FileHash -LiteralPath $Installer -Algorithm SHA256).Hash.ToLowerInvariant()
$message = [Text.Encoding]::UTF8.GetBytes("OrbitTune-update|$($Version.TrimStart('v','V'))|$sha")
$key = if ($BackupKey) { [System.Security.Cryptography.CngKey]::Import([IO.File]::ReadAllBytes($BackupKey), [System.Security.Cryptography.CngKeyBlobFormat]::Pkcs8PrivateBlob) }
       else { [System.Security.Cryptography.CngKey]::Open('Orbit Tune Release Signing') }
$ecdsa = New-Object System.Security.Cryptography.ECDsaCng($key)
$ecdsa.HashAlgorithm = [System.Security.Cryptography.CngAlgorithm]::Sha256
$signature = $ecdsa.SignData($message)          # 64 bytes: r || s
if (!$ecdsa.VerifyData($message, $signature)) { throw 'Signature check failed.' }
[IO.File]::WriteAllText("$Installer.sig", [Convert]::ToBase64String($signature))
"Signed $([IO.Path]::GetFileName($Installer)) v$($Version.TrimStart('v','V')) sha256 $sha"
