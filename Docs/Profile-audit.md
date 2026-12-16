# Profile review — 0.23.3.56

This is a source/configuration audit, not an in-game FPS or input-latency certification. No game executables ran here. All-game, all-hardware “best settings” claims would need real gameplay evidence. Fixture files below are constructed test inputs, not captured current-release game files.

## Delivered changes

- Game Bar: remove only Microsoft.XboxGamingOverlay for the current account; do not enumerate or remove Xbox/Gaming Services dependencies. Reinstall opens its Store listing. Package actions were mocked for testing.
- Minecraft Java: official-launcher options.txt only; Fast graphics, reduced particles, entity shadows/clouds/V-Sync off, reduced biome blend and render distance capped at eight chunks. Lower existing distance, controls, worlds, resolution and FPS limit remain intact. Custom launchers are not searched automatically.
- Palworld: recognised local Windows/WinGDK GameUserSettings.ini graphics keys only. Never touch world/server settings. Live-build acceptance remains to be checked on Windows.
- Rocket League: profile retired after an observed large FPS regression when a modified settings file was replaced by a game-generated file. Existing Orbit backups remain restorable.
- Fortnite: also disable existing V-Sync setting. The renderer is not silently switched; Epic's Performance mode remains an in-game choice.
- MW4 (0.23.3.79): RendererWorkerCount is set from the detected CPU (one CCD on 12/16-core Ryzen, P-cores on Intel hybrid, otherwise cores minus one; max 7). Upscaler from the GPUName in the file (Windows GPU as fallback): DLSS Performance on RTX; FSR 4 (if listed) or FSR 3 Performance on AMD; unchanged on Intel/GTX. Values are checked against the "one of" list in the file. Settings based on a community config supplied by Sam; hardware IDs, audio, controls and display values in it were deliberately not copied.
- BO7: preserve renderer-worker allocation rather than guessing a universal core count. Existing BO7 GPU-specific profile remains; optimal VRAM/upscaler choices still depend on hardware.
- CS2: the cfg controls FPS limits, not all graphics settings. It is shown as Create CFG, with the required launch-option instruction. Menu cap 120; gameplay uncapped.
- Warzone: temporarily paused. Previous code called the MW4/cod26 handler and shared its managed/restore identity. Do not enable until a verified Warzone schema is available.
- EA SPORTS FC 27: edit only recognised keys already present in `fcsetup.ini`. Preserve resolution, refresh rate, frame cap, render scale, display mode, DirectX selection, controls and audio. Check both current Local AppData and Documents locations because early-access installs have been reported in both.
- Overwatch 2: recognise current and legacy key names. Enable the existing high-tick/reduced-buffering equivalents and lower supported effects while preserving refresh, FOV, FPS cap, display mode, render scale, GPU identity and audio.
- Battlefield 6: use the captured current `PROFSAVE_profile` schema as a compatibility reference, but edit only matching rendering keys in the user's own profile. Preserve resolution, refresh, HDR, texture quality, upscaler, anti-aliasing and FPS cap; apply NVIDIA low-latency mode only on detected NVIDIA systems.
- Apply operations: terminating write errors; collected backups rolled back on failure; unmatched schemas fail rather than reporting a successful profile.

## Executable checks

Run Tests/GameConfigs.Tests.ps1 and Tests/ProfileAudit.Tests.ps1 with PowerShell. Tests cover FC 27, Fortnite, VALORANT, Apex, Marvel Rivals, Overwatch 2, Battlefield 6, Siege, Halo, MW4, BO7 (AMD fixture), PUBG, THE FINALS, Delta Force, League, Minecraft Java and Palworld; CS2 creation/restore; unknown-schema rejection; rollback; and exact-package Game Bar removal with mocks.

Tests check recognised changes, unrelated-setting preservation and byte-for-byte restoration. They cannot establish whether a live game accepts every enum/key, whether cloud sync overwrites a file, or whether a setting improves real performance. PowerShell is unavailable in the current build environment, so the updated fixtures and WPF executable still require the normal Windows release test.

## Guidance consulted

- Epic, Fortnite Performance mode: https://www.epicgames.com/help/fortnite-battle-royale-c-202300000001636/technical-support-c-202300000001719/how-do-i-enable-performance-mode-in-fortnite-a202300000013270
- Halo Support, competitive settings: https://support.halowaypoint.com/hc/en-us/articles/21193250866196-Recommended-Competitive-Settings-for-Halo-Infinite
- Halo Support, settings guide: https://support.halowaypoint.com/hc/en-us/articles/4407649252116-Guide-to-Halo-Infinite-Game-Settings
- Intel, Minecraft performance guidance: https://www.intel.com/content/www/us/en/gaming/resources/how-to-boost-fps-minecraft.html
- Microsoft, scoped package removal: https://learn.microsoft.com/en-us/powershell/module/appx/remove-appxpackage
- Game Bar Store listing: https://apps.microsoft.com/detail/9NZKPSTSNW4P
- EA, FC 27 PC deep dive and expanded graphics controls: https://www.ea.com/games/ea-sports-fc/fc-27/news/pitch-notes-fc27-pc-deep-dive
- Intel Community, established `fcsetup.ini` graphics keys: https://community.intel.com/t5/Intel-ARC-Graphics/Fc-25-Black-Screen-at-Half-time-Intel-arc-B580/m-p/1705192
- EA Forums, established `WAITFORVSYNC` config behaviour: https://forums.ea.com/discussions/fc-24-technical-issues-en/re-pc-stuttering-eafc-24/7852118

These sources support the general setting choices and removal mechanism, not every game's private configuration-file schema.
