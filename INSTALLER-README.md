# Orbit Tune installer

The finished file to send to other Windows PCs is:

`artifacts\installer\Orbit-Tune-Setup.exe`

## Build on Windows

1. Open the checked-out source folder.
2. Double-click `BUILD-SETUP.bat`.
3. Accept the official .NET 8 SDK or Inno Setup installation if either is missing.
4. The AMD ADLX bridge also needs CMake + the Visual C++ x64 toolchain. If those are not installed, use the included GitHub Actions build (the Windows runner already has them).
5. Wait for the installer folder to open.
6. Send `Orbit-Tune-Setup.exe` to your friends.

The resulting installer contains a self-contained Windows x64 build. Give users only `Orbit-Tune-Setup.exe`; they do not need the source, the .NET SDK, or Inno Setup.

## Publish with GitHub Actions

The included `.github/workflows/build-installer.yml` workflow builds the same installer from the current repository on a Windows runner. Run **Build and publish Orbit Tune installer** from the Actions tab for a downloadable test artifact, or push a version tag such as `v0.23.3.4` to create a public release.

Tagged builds attach these files to the matching GitHub release:

- `Orbit-Tune-Setup.exe`
- `Orbit-Tune-Setup.exe.sha256`

Orbit Tune's updater expects those exact asset names.

## SmartScreen

The installer is unsigned. Windows may show an Unknown publisher warning. A trusted code-signing certificate is recommended before wide public distribution or any paid release.
