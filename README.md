# Orbit Tune 0.23.3.72 — free, no-account edition

Orbit Tune is a free Windows 11 optimisation and diagnostic utility focused on clear, reversible changes rather than exaggerated performance claims. Every optimiser feature is included without accounts, payments, subscriptions or licence keys.

## Orbit Tune access

- Live CPU, GPU and memory monitoring
- Windows gaming and power controls
- GPU tools with a laptop-aware NVIDIA Gaming Optimisation profile, individual reversible NVIDIA driver controls and AMD ADLX controls
- Focused Network page with reversible adapter tuning, DNS controls and per-game traffic priority
- Individual App Optimiser profiles with recognisable logos for Adobe Creative Cloud, Brave, Discord, Firefox, Chrome, Edge, OBS, Spotify, Steam, Streamlabs and supported gaming utilities. Discord includes reversible startup and session priority changes plus manual Overlay and Clips guidance.
- Game configs with automatic backups
- Professional competitive profiles for EA SPORTS FC 27, Black Ops 7, Fortnite, Counter-Strike 2, Apex Legends, VALORANT, Marvel Rivals, Overwatch 2, Battlefield 6, Rainbow Six Siege, Modern Warfare 4, Halo Infinite, PUBG, THE FINALS, Delta Force and League of Legends; Warzone remains visibly paused until its current schema is verified
- Scan-first selectable cleaner with real category sizes, plus non-destructive health checks
- Quality-of-life Windows controls
- Backup, restore point and recovery tools
- Simple focused tools: Autoruns and Storage in Cleaner / Health, plus an Internet Quality Test on the Network page

The Internet Quality Test measures idle ping, loaded ping, jitter, packet loss, download throughput and bufferbloat without changing adapter settings.

## Distribution

Orbit Tune is distributed as one file: `Orbit-Tune-Setup.exe`. Users double-click it to install the app; they do not need the source tree, .NET SDK, or Inno Setup.

## Build the installer

On a Windows development machine, double-click `BUILD-SETUP.bat`. The finished installer is written to:

`artifacts\installer\Orbit-Tune-Setup.exe`

GitHub Actions also builds the installer directly from the current repository. See `INSTALLER-README.md` for release details.

## Safety principles

- Back up supported settings before changing them.
- Keep restore controls visible and explicit.
- Do not manually defragment confirmed SSDs.
- Do not disable protected Windows, security or hardware entries in the Autoruns.
- Do not claim that a setting improves performance without a repeatable measurement.
- Do not use irreversible Component Store `/ResetBase` cleanup.
