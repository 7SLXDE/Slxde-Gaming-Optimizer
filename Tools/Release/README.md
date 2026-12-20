# Releasing Orbit Tune

From v0.23.3.83 the app only installs updates that carry a signature made with Orbit Tune's own key.
The keys are not in this repository.

- **Main key:** stored in Windows' key storage for Sam's account on his PC, named "Orbit Tune Release Signing". It cannot be exported.
- **Backup key:** the file `Orbit Tune BACKUP signing key - move to USB.p8`. Keep it on a USB stick, not on the PC or online.
  Use it only if the main key is lost.

## Each release

1. Push the version tag as usual. GitHub Actions builds `Orbit-Tune-Setup.exe` and `.sha256` and publishes the release.
2. Download `Orbit-Tune-Setup.exe` from that release.
3. Sign it:

   ```powershell
   powershell -ExecutionPolicy Bypass -File Tools\Release\Sign-OrbitRelease.ps1 -Installer <path to Orbit-Tune-Setup.exe> -Version 0.23.3.83
   ```

   With the backup key, add `-BackupKey <path to .p8 file>`.
4. Upload the new `Orbit-Tune-Setup.exe.sig` to the same GitHub release.

Until step 4 is done, the app says the update "has not been signed yet" and doesn't install it.

The signed text is `OrbitTune-update|<version>|<sha256 of the installer>`. That means:

- A signature for one version can't be reused for another.
- Someone with access to the GitHub account can't publish an installer the app will accept.
