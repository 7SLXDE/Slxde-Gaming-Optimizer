## 0.23.3.83 — Sound, storage and internet test

- Quality of Life: new Sound group with Loudness Equalisation. Evens out game volume so footsteps and other quiet sounds come through, and switches Windows' sound enhancements back on. On devices whose driver hides the option, Microsoft's effects are added. Everything is backed up and restored exactly when switched off; Windows Audio restarts so it applies straight away.
- Windows: Disable last-access timestamps and Disable 8.3 short file names (the `fsutil disablelastaccess 1` / `disable8dot3 1` settings).
- Optimise DNS: clear message when a VPN (or a network that blocks outside DNS) stops the test, and no leftover backup after a failed attempt.
- Internet quality test now opens inside the app in the app's own design, instead of the separate Tools window.
- New logo (the website's planet) on the welcome screen and sidebar. Welcome screen simplified: logo with a soft glow, name, one line and a Get started button.
- Continue to Orbit no longer flashes the app, hides it and animates it in again; it now animates in once as the welcome screen fades.
- Loudness Equalisation fixed: it failed with "Windows would not let Orbit Tune change your sound devices" because Windows only lets apps set values on sound devices, not full access.
- App Optimiser cards now have banners like Game Configs: big centred logo, brand glow, faded logo on the right.
- Small text (cleaner sizes, card notes, hints) is a little bigger and brighter so it can be read.
- Taskbar battery: no rings; new headset and mouse icons coloured by charge level.
- Security: backups and saved states now live only in an admin-only folder (ProgramData\Orbit Tune), which Orbit locks down on start. Before, some sat in your user folder, where any program could edit them, and Orbit would write them back with admin rights. Existing backups are moved over once.
- Security: updates must carry a signature from Orbit Tune's own key, so a fake installer can't be pushed out even through the GitHub account. Downloads must also come from Orbit Tune's own GitHub releases.
- Support: Settings has a Help and support row with orbittunesupport@gmail.com.
- Tidy-up: removed the unused Internet tab from the Tools window (the test lives in the main window now), old SLXDE-era images, old backup-folder lookups and leftover names.
- Live performance graph: straight, glowing lines and a scale that fits the readings (25 / 50 / 75 / 100%) instead of a wavy line squashed at the bottom.

## 0.23.3.81 — Release of the 0.23.3.79 changes

- Same app as 0.23.3.79, below. The 0.23.3.79 and 0.23.3.80 release builds did not publish: the release step read the app version with a trailing space after a second settings block was added to the project file. Fixed.

## 0.23.3.79 — Modern Warfare 4 profile

- **Modern Warfare 4 profile extended:** more low-cost graphics settings, frame generation off, menu and background FPS limits, and the game's render threads set to suit your CPU (Ryzen dual-CCD and Intel P-core aware).
- **Upscaler picked for your card:** DLSS Performance on NVIDIA RTX, FSR Performance on AMD (FSR 4 where the game offers it, otherwise FSR 3). Intel and GTX cards keep the upscaler you chose.
- Turns off the game's settings cloud sync so it can't overwrite the profile. Restore puts back your original file exactly.
- The profile only writes values the game itself lists as accepted.
- **Taskbar battery levels** (Quality of Life): wireless mouse, headset, keyboard and controller charge next to the clock, with a level ring, low and charging colours, and light and dark taskbar support. It runs as a small separate program without administrator rights, so it stays on with Orbit closed. Device readings come from the free BatteryHub app by krisgfx, which must be installed.
- **Stop drives sleeping** and **Disable PCIe power saving** (Windows, Power profiles): work with every power plan, plugged in only, with exact undo.
- **Bufferbloat mode** (Network): keeps ping steadier while this PC downloads, at the cost of download speed.
- **Every switch checked on and off.** A new test runs all of them against a pretend PC and compares what they change with what they say. It found and fixed:
  - **Opt out of Windows CEIP** set the opposite value. If you had it on, switch it off and on again.
  - **Disable Bluetooth Services** was refused by Windows when a Bluetooth helper service was running.
  - **CPU power throttling, background apps and the low-latency adapter profile** lost your original settings if applied twice.
  - **Wi-Fi Gaming Profile** skipped options that Intel numbers, such as "5. Highest" transmit power.
  - **Logitech, Razer, Corsair, SteelSeries and clip app profiles** missed startup entries installed for all users, so the app could still start with Windows.
  - Switches that find nothing to change (no network adapter, no launchers) now say so and stay off.
- **Works straight away:** mouse acceleration, hover and menu delay, key repeat, Sticky Keys pop-ups, window animations, file extensions and hidden files no longer wait for a sign-out.
- **Fixed: turning USB power saving back on** could report success without changing the power plan, because Windows does not allow the value to be deleted.
- **NVIDIA Control Panel optimisation fixed and reworked** (GPU page):
  - It could be switched on but not off. Switching off now puts your previous settings back.
  - Trilinear optimisation was being turned off instead of on.
  - Undoing it leaves per-game NVIDIA profiles, and anything else you changed since, alone.
  - Shows on laptops and PCs that also have built-in Intel or AMD graphics, and is undone by Restore Windows defaults.
- **AMD driver switches removed for now.** If you had any on, use Restore Windows defaults for recording and overlay, and AMD Software for the rest.
- **Smoother launch:** the opening animation now waits until the window is visible, and background checks wait until it has finished.
- **18 new Debloat options**, all with exact undo: Recall and Windows AI, location, online speech, File Explorer ads, Start menu account prompts, folder type scanning, classic right-click menu, Explorer Home and Gallery, compatibility scans, map downloads, device companion apps, notification pop-ups, Storage Sense, motherboard auto-installers, device install pop-ups, error reporting, Insider and demo services, search indexing.

## 0.23.3.78 — First public build of the 0.23.3 line

- Same app as 0.23.3.77. Released under a new number because the 0.23.3.77 release build stopped on a test that broke with Windows line endings (now fixed).

## 0.23.3.77 — Welcome screen and GPU header

- **New welcome screen:** much bigger logo with orbit rings and a glow, a large Orbit Tune wordmark, drifting stars, and a load animation (logo spins in, title sharpens, text and button rise in, shine across the button). Continue fades it out and plays the app intro.
- **GPU page header** is now a slim one-line strip (coloured dot, GPU name, small Open AMD Software / NVIDIA button) instead of a big card.

## 0.23.3.76 — Plain-English descriptions, motion and clean-up

- **Every description rewritten in plain English** (controls, game and app profiles, AMD driver controls): what it does and what it means for you, no jargon.
- **Fonts consistent everywhere:** Space Grotesk headings and DM Sans text on every page (no more Segoe UI on some pages).
- **Bigger description text** on control, profile and settings cards; small notes raised to a readable size.
- **Motion:** the app opens with the sidebar sliding in and cards arriving one after another; pages fade up when you switch; buttons press in, toggles spring, cards lift on hover, result pop-ups scale in. Reduce animations in Settings turns it all off.
- **Clean-up:** calmer card borders, hover highlight, and a live status line on the dashboard instead of "Ready to enhance your system performance?".

## 0.23.3.75 — Launch, chart, Settings and new game profiles

- **Fixed: fonts and icons missing in builds.** Interface files (fonts, icon set, some game art) were packed inside the exe and not found. Content files are now kept next to the exe.
- **Fixed: grey flash and blank-window hang at launch.** The window stays invisible (DWM cloak) until the interface has drawn, with a 6-second safety net; the browser itself is no longer hidden.
- **Live performance chart redesigned:** fixed 60-second axis, every reading plotted as a smooth line, filled gradient, dashed guides.
- **Settings page redesigned** with General, Privacy and About tabs. New: Start with Windows (logon task with highest privileges), Reduce animations, reset interface preferences.
- **New game profiles:** Roblox (lowest manual graphics quality), ARC Raiders (Unreal low-cost profile, V-Sync/dynamic resolution/FPS cap off, motion blur and lens distortion off), Rocket League (pro-style visuals, transparent goalposts kept).
- **Removed** the Capture software and OneDrive gaming pause app cards.

## 0.23.3.74 — Timer resolution, Fortnite Performance mode, windowed games

- **New Windows toggle: High-resolution timer.** Sets `GlobalTimerResolutionRequests` (exact backup) and Orbit Tune holds a 0.5 ms system timer while it is open, minimised included. Restart once after enabling. Uses slightly more power.
- **Fortnite profile switches to Performance mode** (`PreferredRHI=dx11`, `PreferredFeatureLevel=es31`), added only inside the `[D3DRHIPreference]` section the game already writes.
- **Fortnite and VALORANT profiles turn on Windows optimisations for windowed games** if they are off, reusing the standalone toggle and its backup, which then shows as on.
- **New Network toggle: Disable packet coalescing.** Turns off TCP receive segment coalescing on the active adapter and UDP receive offload, with exact restore.
- **Chrome, Edge and Brave optimisers do more:** Chrome usage reporting off; Edge sidebar and optional diagnostic data off; Brave usage reporting, Rewards, Wallet and VPN off. Settings added to an existing backup are now saved too.
- **Fixed:** restoring a backup with more than one saved setting (browser policies, Bluetooth and printing services, Copilot) failed under Windows PowerShell 5.1, which Orbit Tune uses, because the saved list was read as one item.

## 0.23.3.73 — Launch polish, MSI mode, Nagle, app and game profile fixes

- **No grey flash at launch.** The interface stays hidden until it has loaded, and the window and browser surface use the app's own dark colour from the first frame.
- **Readable performance chart.** The 0-100% scale labels had no colour set and drew in black; they are now light purple-grey, and the time labels are brighter.
- **GPU MSI mode is back as a toggle** on the GPU page (MSI interrupts plus High interrupt priority for the main GPU), saving the exact previous values. Replaces the "Undo MSI Mode" button. Many current drivers already use MSI.
- **New Network toggle: Disable Nagle's algorithm** (TcpAckFrequency and TCPNoDelay on the active connection), with exact backup and restore.
- **App Optimiser startup entries are found properly.** Startup matching now checks the user and machine-wide Run keys with wildcards, so Firefox's generated "Mozilla-Firefox-<id>" entry and Adobe's machine-wide entries are found. Each found value is backed up exactly. Results now say when no startup entry existed instead of always reporting success.
- OBS and app ini files are written without a byte-order mark.
- **Game configs:** Fortnite now turns off dynamic resolution, motion blur and grass, and sets Reflex On + Boost on NVIDIA. Overwatch also matches the current `LightQuality` key. FC 27 also lowers lighting, effects, terrain and terrain decoration, turns off future-gen visuals and dynamic resolution. Counter-Strike 2 now also tunes `cs2_video.txt` (Boost Player Contrast on, V-Sync off, low textures/shaders/particles, AO and FSR off, Reflex on; shadows left as they are). All existing-key only and backed up.
- New test `Tests/AppStartup.Tests.ps1` (wildcard match, exact restore, honest "not found").

## 0.23.3.72 — Exact Debloat restore and power-plan fixes

- **Debloat now restores exactly.** All 39 Debloat options moved from a generated script into `Modules/Debloat.ps1`. Each option saves the exact previous state before its first change: registry values, service start types and running state, scheduled tasks, optional Windows features, hibernation and USB selective suspend. Restore puts that state back. Previously Restore wrote fixed "defaults" and every apply reported success even when steps failed.
- Debloat options that change the same values as a standalone toggle (Search highlights, tailored experiences, feedback prompts, setup suggestions, lock-screen notifications, audio ducking, file extensions, driver updates, auto-restart, accessibility prompts) share that toggle's backup, so applying both can never save an already-changed value as the "original".
- Debloat reports which options failed, keeps failed restores for a retry, and allows enough time for optional Windows features to change. Without any saved Debloat backups (changes from older builds), Restore still applies the Windows defaults older builds used, now without the "mute all other sounds" audio bug.
- **The "Windows Balanced plan" toggle only switches plans.** It used to also rewrite display, sleep and hibernate timeouts and wake timers, and re-enable USB selective suspend, without saving anything. That silently undid the "Disable USB power saving" control.
- **The Orbit performance plan no longer sets "never turn off the screen / never sleep"**, including on battery. That gained nothing in games, drained laptops and risked OLED burn-in. It now changes only USB selective suspend and PCIe link power management while plugged in.
- **Toggles no longer get stuck on.** Switching off a toggle Orbit has no saved change for (for example a change from an older build) now clears the toggle and says Windows was left as it is, instead of reporting a failure and staying on. Real errors are still reported.
- Large Send Offload now checks that the driver accepted the change instead of always reporting success.
- Toggle actions get 180 seconds instead of 60, so network-adapter changes (which restart the driver per property) and the DNS test are not killed half-way.
- Built on Windows (dotnet publish, no errors or warnings). All four test suites pass after fixing the tests themselves: GameConfigs used a PowerShell 7-only encoding name, and GameConfigs / ProfileAudit matched line ends without allowing for Windows CRLF. The app's own output was correct. Toggles not yet smoke-tested on a real PC.

## 0.23.3.71 — Remove Performance Lab and the old optimiser

- **Removed Performance Lab.** The hidden Benchmark Lab and Stutter Analyser, their latency-trace functions and the bundled PresentMon tool are gone. Autoruns, Storage and the Internet Quality Test are unchanged and now open in a dedicated Tools window (`ToolsWindow`). Autorun rollback history keeps its existing folder, so earlier changes can still be restored.
- **Removed the old console optimiser.** `GamingOptimizer.ps1` and its menus are gone, along with 66 console-only functions and the modules that held nothing else: QualityOfLife, Specs, DisplayTweaks, Gaming, OverlayDetection, RestorePoint and the old AMD screenshot-profile module (AmdSettings).
- **Removed the pre-redesign compatibility interface** (MainWindow) and the windows only it used: Analysis, AMD Settings, Guide and Game Picker, plus their image assets. If WebView2 is missing, Orbit now links to Microsoft's WebView2 download instead. The Debloat page's script builder moved to `Services/DebloatScripts.cs` unchanged, except that its audio-ducking restore now returns to the Windows default instead of "mute all other sounds".
- Removed `Enable-GuiOptimizerScripts`, which changed the user's PowerShell execution policy and was never needed.
- Unused diagnostic helpers (memory speed, Resizable BAR, CPU topology and similar) are kept for a future Setup check page.
- Source is about 3 MB smaller. The UI smoke test passes: 182 rendered commands are authorised and defined. Not yet built or run on Windows.

## 0.23.3.70 — Registry safety and exact restores

- **Fixed settings being wiped.** 33 calls used `New-Item -Force` on registry keys that already exist. In Windows PowerShell this deletes and recreates the key, erasing every other value in it. Affected keys included `Control Panel\Desktop` (font smoothing, DPI, visual-effects mask), `Control Panel\Mouse`, `Explorer\Advanced`, `DirectX\UserGpuPreferences`, `GameBar` and background-app permissions. All now use `Confirm-OrbitRegKey`, which only creates a key when it is missing. This is a likely cause of the text-rendering changes the 0.23.3.58 guard was added for.
- **Restore now means "put back what was there".** Game Mode, Game DVR, HAGS, mouse acceleration, hover delay, menu delay, Explorer start page, right-click End Task, startup delay, file extensions, hidden files, Explorer full path, Search highlights, audio ducking, accessibility prompts, driver updates, auto-restart, tailored experiences, feedback prompts, setup suggestions and lock-screen notifications now save the exact previous value before changing it. Restore puts that value back, or removes the value if it did not exist before.
- Without a backup (changes made by older builds), an individual restore applies the Windows default and says so. The bulk "Revert Windows Opti" skips settings Orbit has no record of changing.
- "Revert Windows Opti" now returns to the power plan that was active before Orbit, instead of forcing Balanced and changing display/sleep timeouts. It also restores Fast Startup, power throttling, driver updates and auto-restart (previously their toggles were cleared without the settings being reverted), no longer forces location access to Allow, and reports any setting that fails instead of always saying it succeeded.
- Fixed audio ducking restore setting Windows to *mute all other sounds*; it now returns to the Windows default.
- Fixed Memory Integrity and Multiplane Overlay restores. A duplicate `Get-OrbitRegistryValueState` in WindowsTweaks.ps1 replaced the caution version, so their backups had no path or kind. Restores now also recover those incomplete backups from older builds.
- Memory Integrity now refuses with a clear message when it is controlled by policy/MDM or locked in UEFI, instead of reporting a change that will not apply.
- The anti-cheat check no longer matches VS Code (the old `cod` pattern matched any name containing "cod").
- "Input responsiveness" now changes only the hover delay, and "Reduce menu delay" only the menu delay, so their restores cannot overwrite each other or the mouse-acceleration setting.
- Retired GPU MSI Mode: current GPU drivers already use MSI, and no repeatable benefit was measured. An "Undo MSI Mode" action remains for older builds.
- Security: scripts Orbit runs as administrator (PowerShell actions, Performance Mode, repairs and downloaded updates) are now written inside the protected app folder instead of `%TEMP%`/`%LOCALAPPDATA%`, so a non-elevated program cannot swap them before they run. Release builds load `Modules` only from the app folder.
- PowerShell actions are no longer reported as errors just because a tool wrote a notice to stderr; failure is decided by the exit code.
- The console menu no longer offers "Disable IPv6", and IPv6 commands report real failures.
- Added `Tests\RegistrySafety.Tests.ps1`, which fails on unguarded registry `New-Item` calls, parse errors and duplicate function names across modules.
- Not yet built or run on Windows: build, run the tests and smoke-test the toggles before release.

## 0.23.3.69 — Windows media compatibility

- Removed Photos, Clipchamp, Films & TV/Media Player and Zune Music packages from Restrict background apps.
- Added a recovery command that restores the exact saved permissions for media packages changed by older Orbit builds.

## 0.23.3.68 — Profile-card display fix

- Restored game cover sizing so artwork cannot force the three-column grid wider than the workspace.
- Restored app wordmark positioning and truncation inside profile headers.
- Prevented profile cards, visuals and bodies from contributing oversized minimum widths.

## 0.23.3.67 — Free, no-account edition

- Removed the Supabase account gate, email/password login and social-login interface.
- Removed the preview lock and made every control available immediately.
- Orbit Tune no longer depends on an online account service.

## 0.23.3.66 — Free edition

- Kept email/password, Google and Discord account sign-in while making every optimiser feature free.
- Removed Stripe Checkout, subscriptions, billing management, redeem codes and entitlement checks.
- Replaced paid-plan language with clear free-access messaging.
- Controls now require only a signed-in Orbit account when account services are configured.

## 0.23.3.65 — Retire Rocket League config

- Removed the Rocket League profile from both interfaces and removed its apply function after a user observed substantially higher FPS with a game-generated config. Existing Orbit backups can still be restored. The individual setting responsible was not isolated.

## 0.23.3.64 — Launch entitlement ordering

- Stripe events now update access through a restricted database function that preserves complimentary access and ignores older events.
- The webhook requests the subscription’s current state before applying a delayed event. Run migration 003 before deploying the updated webhook.
- A public installer still requires a Windows build and live payment-flow validation.

## 0.23.3.63 — Text-rendering protection coverage

- Protected per-monitor ClearType values in addition to global smoothing, DPI and text scaling.
- Extended the guard to Debloat apply/restore and Cleanup actions in the main interface.
- A detected protected-setting change now reports the action as unsuccessful and identifies any value that could not be restored.
- This protects settings from actions in this build; it cannot identify or repair changes made by other tools or older builds before the guard captured a baseline.

## 0.23.3.59 — Honest internet quality results

- Separated latency/bufferbloat quality from packet-loss warnings so one missed ping no longer labels an otherwise strong connection as `Poor`.
- Packet loss now shows the real failed-reply count as well as the percentage (for example, `2.5% (1/40)`).
- Added a clear retest recommendation for a single lost reply and an Ethernet troubleshooting recommendation when repeated replies are lost.
- Rebuilt the Internet screen with Orbit-style result cards, clearer hierarchy and a readable explanation panel instead of a spreadsheet-like result table.

## 0.23.3.58 — Windows text-rendering protection

- Added a native guard around every Orbit PowerShell control. It snapshots font smoothing, ClearType contrast/orientation, DPI, text scaling and the global visual-effects mask before the action.
- If an Orbit action changes any protected text-rendering value, Orbit restores the exact previous value immediately and records the action name in `text-rendering-protection.log`.
- Confirmed the current Orbit modules do not write ClearType, font smoothing, DPI, text scaling or the global visual-effects mask. Broad third-party "best performance" visual presets remain outside Orbit's control.

## 0.23.3.57 — Optional Windows privacy and keyboard controls

- Added Windows CEIP opt-out and optional inking/typing diagnostic-data controls for supported Pro, Enterprise and Education editions. Both save and restore the previous policy values; neither claims to disable required Windows diagnostics.
- Added a direct link to Windows inking and typing personalisation settings for all editions, including Home.
- Added a held-key repeat-speed preference with previous-value restore. This does not change gaming keyboard input latency.

## 0.23.3.56 — Control Order and Discord Session Priority

- All control page toggles now appear before Run, Open, Create and other one-time actions, including with alphabetical sorting.
- Discord's profile disables automatic startup and lowers the priority of running Discord processes for the current session. Switching it off restores startup and the priority of those same processes if they are still running.
- Added in-app steps for Discord Overlay and Clips, with hardware acceleration labelled as an optional manual test. Discord's private setting files are not rewritten.
- Replaced the oversized caution confirmation with a compact dialog: a short trade-off summary and Cancel / Apply actions, without an icon or checkbox.

## 0.23.3.55 — App Library and Dashboard Polish

- Added individual, reversible App Optimiser cards for Adobe Creative Cloud, Brave, Firefox, Chrome, Edge, Steam and Streamlabs, with recognisable product logos.
- Kept licensing, application updates, browser security, user profiles, cloud saves, scenes and encoder settings untouched by the new profiles.
- Added official publisher artwork to the EA SPORTS FC 27 and Battlefield 6 cards.
- Moved AMD Recording / DVR and Radeon Overlay out of the generic GPU grid and into the AMD Software section.
- Aligned the dashboard backup and active-game cards with the Live performance and System overview columns below.

## 0.23.3.54 — Verified Game Profile Update

- Added a reversible Battlefield 6 profile using the captured current Frostbite `PROFSAVE_profile` format without replacing the user's complete file.
- Updated Overwatch 2 for current and legacy setting names while preserving refresh rate, FOV, FPS cap, display mode, GPU identity and audio preferences.
- Added Rocket League's existing `OneFrameThreadLag=False` competitive setting without inventing the key on unsupported configs.
- Added apply, restore and preservation fixtures for the new Battlefield and Overwatch mappings.

## 0.23.3.53 — EA SPORTS FC 27 Profile

- Added a reversible EA SPORTS FC 27 competitive profile for the game's existing `fcsetup.ini` file.
- Reduces only recognised V-Sync, MSAA, hair, crowd, grass, motion-blur, cloth and ambient-occlusion settings already written by the installed game.
- Preserves resolution, refresh rate, FPS cap, render scale, display mode, DirectX selection, controls, audio, unknown settings and any pre-existing read-only attribute.
- Checks current Local AppData and Documents config locations, backs up every changed file and restores exact original bytes.

## 0.23.3.52 — Compact Action Results

- Replaced the wide action-result screen with a compact centred Orbit dialog.
- Removed the tick, left accent stripe and decorative oval so results use a cleaner title, message and Close action.
- Successful result text no longer repeats the technical `Success -` prefix, and already-completed actions are labelled clearly.

## 0.23.3.51 — Sign-in Success Spacing

- Tightened the space between the Orbit Tune brand lockup and the sign-in success message so the callback card reads as one cohesive group.

## 0.23.3.50 — Reversible Windows Telemetry Control

- Added a **Disable Windows Telemetry** toggle to Windows optimisation controls.
- The toggle stops and disables only the Connected User Experiences and Telemetry (`DiagTrack`) service; Windows Update remains enabled.
- Orbit saves the original service startup type, delayed-start flag and running state, then restores those exact values when switched off.
- **Restore Windows defaults** now restores DiagTrack whenever an Orbit telemetry backup exists.

## 0.23.3.49 — NVIDIA Gaming Optimisation

- Added a prominent one-toggle **NVIDIA Gaming Optimisation** profile on the GPU page, backed by the existing exact NVIDIA driver-profile backup and verification path.
- The profile is hardware-aware: desktops include **Prefer maximum performance**, while laptops deliberately leave global maximum-performance power mode untouched to reduce unnecessary heat and power draw.
- Recommended NVIDIA profile settings now cover highest refresh rate, high-performance texture filtering, shader cache + unlimited cache size, no global NVIDIA FPS cap, anisotropic sample optimisation and trilinear optimisation.
- Removed the old global **Maximum pre-rendered frames = 1** tweak from Orbit's NVIDIA controls; Reflex / Low Latency Mode stays game-controlled instead.
- V-Sync is no longer part of the one-click recommended profile because G-SYNC users may rely on driver V-Sync; the force-off control remains available individually.
- Orbit deliberately leaves DLSS overrides, G-SYNC, Battery Boost, per-game Resizable BAR, clocks, voltage and fan controls to the game or NVIDIA App.
- The legacy NVIDIA apply/restore action now routes through the same device-aware profile instead of an older static preset.

## 0.23.3.48 — Device-aware CPU Boost Mode

- CPU Boost Mode now automatically detects desktops versus laptops.
- Desktops use Windows `Aggressive` boost mode while plugged in for faster boost response.
- Laptops use `Efficient Aggressive` while plugged in for a better performance/heat/power balance.
- Battery/DC boost settings are left unchanged on laptops.
- Switching the toggle off still restores the exact previously captured AC boost value.

## 0.23.3.47 — CPU Boost self-repair

- CPU Boost Mode now automatically repairs the incomplete/unreadable backup files that older Orbit builds could leave behind.
- Legacy backup files are preserved with a timestamp instead of blocking the toggle.
- Switching CPU Boost off with a broken legacy backup now clears the stuck Orbit state safely without changing an unknown Windows value.
- A fresh valid backup is captured automatically the next time CPU Boost Mode is enabled.

## 0.23.3.46 — Safer background-app restriction

- Changed Restrict background apps from a blanket global switch to a conservative per-app rule for supported non-essential Store apps.
- Leaves core gaming/Windows infrastructure alone and restores exact captured per-app values when switched off.

## 0.23.3.45 — Release-candidate polish and reliability

Version alignment, missing toggles/state wiring, diagnostic-card cleanup, CPU Boost restore hardening, honest command errors, service-restore fixes, per-user WebView2 storage and build gates. See Docs/Release-review-0.23.3.45.md for remaining release blockers.

# v0.23.3.43

- Added simple, reversible **Disable Windows Copilot**, **Disable Bluetooth Services**, and **Disable Printing Services** controls.
- Added AMD-only **Disable AMD Recording / DVR** and **Disable Radeon Overlay** controls with saved registry state and restore.
- Kept **Disable Enhanced Sync** in the existing AMD driver controls.
- Renamed the existing GPU MSI control to the simpler **Optimise Device Interrupts** label.
- Existing Network Adapter Optimiser, USB power saving, mouse acceleration, browser background apps, Windows Update sharing, CPU power throttling and CPU Boost Mode remain in place rather than being duplicated.

## v0.23.3.42

- Fixed the new simple gaming controls being rejected as unauthorised by the WebView command allow-list.
- Added all v0.23.3.40/41 simple gaming actions and restores to the runtime allow-list.
- Bumped the embedded web revision so the corrected UI is loaded instead of a cached copy.

# Orbit Tune v0.23.3.41

- Added beginner-friendly CPU Boost Mode with exact restore.
- Added Prioritise Games & Apps using Windows' normal foreground scheduling profile, with restore.
- Added a simple Windows Update peer-sharing toggle while keeping Windows Update enabled.
- Expanded Browser Optimiser to Chrome, Edge and Brave.
- Added simple Gaming Display and installed-driver checks to GPU Tools.
- Added a simple virtualisation status check; nothing is disabled automatically.
- Added Audio Enhancements shortcut for headset/microphone troubleshooting.
- Added a read-only Winget app-update check rather than a blind update-all action.
- Removed Internet benchmark/test cards from the main Network and Tools pages to keep Orbit Tune simpler for non-technical users.
- Kept existing Network Pack, USB Power Guard, Game Bar removal, refresh-rate, restore and hardware-aware features intact.

## 0.23.3.39 — Windows ordering and useful preferences

- Moved Game Bar uninstall/reinstall beside the lower Windows button actions.
- Adjusted app-logo left spacing and Razer optical centring.
- Replaced subtle appearance switches with saved Compact cards and Start page preferences.

## 0.23.3.38 — Complete game artwork and corrected app icons
- Bundle cover artwork for every game, including the paused Warzone card.
- Rename the Overwatch display card and replace its old Overwatch 2 season banner.
- Replace the inaccurate Logitech G mark with official vector geometry; use Wallpaper Engine's own icon.
- Use neutral category symbols for combined browser, launcher and capture profiles instead of another app's logo.
- Preserve config actions, automatic backups and restored values.

## 0.23.3.37 — Profile banner layout fix
- Remove inherited absolute icon positioning in text banners so icons and titles occupy separate space.
- Wrap long titles and keep banner height consistent on game and application cards.

## 0.23.3.36 — Game profiles and Game Bar
- Add Minecraft Java and Palworld profiles with automatic backups and restore.
- Add current-account Game Bar uninstall and a separate Microsoft Store reinstall action to Windows Tweaks.
- Add eleven local game covers, larger app identities and clearer descriptions.
- Preserve Rocket League render scale; disable Fortnite V-Sync where exposed; preserve CoD renderer-worker allocation.
- Cap CS2 menu FPS at 120; show its generated cfg as an explicit action requiring a launch option.
- Add transactional rollback and reject unmatched config schemas instead of claiming success.
- Pause the Warzone profile: its previous implementation incorrectly targeted MW4 files.
- Expand executable config fixtures and mocked package-removal checks. These do not measure FPS or end-to-end latency.

## 0.23.3.35 — Full-width graph startup
- Fill the plot width from the first reading while retaining straight segments and hover details.
- Expand the labelled time window with actual collected history, up to 60 seconds.

## 0.23.3.34 — Graph refinement
- Use thin, straight purple graph segments, subtle fill, dashed guides and readable 0–100% labels.
- Show timestamped telemetry across 60 seconds, with hover readings and no synthetic startup history.
- Remove the decorative confirmation symbol and tighten the browser confirmation layout.
- Contain the welcome horizon to prevent an unnecessary scrollbar; short screens can still scroll the account card.

## 0.23.3.33

- Added an Orbit-branded welcome screen and focused login/sign-up cards with stacked Google and Discord buttons.
- Retained existing authentication, preview, checkout and redeem flows.

## 0.23.3.32

- Removed the decorative tick and info chips from profile/debloat information banners, leaving cleaner text-only cards.
- Rebuilt the Orbit account gate around a minimal centred dark-card layout inspired by the clarity of modern VPN login flows, while retaining Orbit branding and its existing authentication actions.
- Added a purple Orbit horizon treatment to the account background instead of copying third-party artwork.
- Restyled Log in / Create account, social sign-in, plan selection and account states to match the newer Orbit Tune visual language.
- Reworked the OAuth browser callback into a matching Orbit-branded success/failure card with a simple Continue action.
- No Windows font, ClearType, DPI or system text-rendering settings were added or changed.

## 0.23.3.31
- Increased evidence drawer label and value sizes so Impact, Restart, defaults and recommendations are readable at a glance.
- Removed decorative icons from tweak/control cards and replaced the info icon with a quiet `Details` text action.
- Removed decorative icons from debloat, AMD and NVIDIA tweak cards for a cleaner current Orbit Tune look.
- Reworked the live-performance SVG sizing and removed the stretched endpoint marker.

## 0.23.3.30

- Reworked the old Performance Lab into a cleaner **Tools** window focused on Autoruns, Storage and Internet only.
- Hid Benchmark Lab and Stutter Analyser from the user-facing Tools UI to keep Orbit Tune simpler.
- Restyled the Tools window to match the current darker Orbit Tune design language.
- Added an info/evidence drawer to Windows, GPU, Network and Controller/KBM control cards with impact, risk, trade-offs, defaults, restore behaviour and conservative evidence notes.
- Added detailed safety/evidence notes for higher-impact controls such as Memory Integrity, MPO, LSO, MSI Mode, HAGS, USB power saving and network tweaks.
- Left the account/login experience unchanged.

## 0.23.3.29

- Fixed **Disable legacy network throttling** failing with `Cannot convert value -1 to System.UInt32`; Orbit now writes the DWORD using `UInt32.MaxValue` instead of PowerShell's signed `0xFFFFFFFF` literal.
- Fixed **Network Pack** failing with `Argument types do not match` on current PowerShell builds by removing the problematic `New-Object List[object]` + array-subexpression path and returning a real object array.
- Kept Network Pack behaviour and MSI Mode placement unchanged.

# Orbit Tune changelog

## 0.23.3.28
- Kept GPU MSI Mode in the Essential GPU section as requested.
- Reworked Windowed Optimisations so Orbit only changes the `SwapEffectUpgradeEnable` token, preserves unrelated DirectX preferences and restores the exact original value.
- Reworked Disable USB Power Saving around controllers, mice, keyboards and other USB/HID input hardware, with exact backup/restore of selective-suspend and device power states.
- Kept the existing debloat model and explicit confirmation flow unchanged.
- Replaced the ineffective `SystemResponsiveness=0` tweak with an optional exact-restore MMCSS 10% setting; Microsoft documents values below 10 as clamped.
- Kept `NetworkThrottlingIndex=ffffffff` as an optional legacy MMCSS experiment, now with honest wording and exact restore rather than a blanket default reset.
- Fixed Restore Windows Defaults calling outdated restore function names.
- Updated stale version metadata to 0.23.3.28.

## 0.23.3.27
- Removed the bundled **Optimise Windows appearance** control after it proved too broad in real-world use.
- Replaced it with four isolated, reversible controls: transparency, taskbar animations, minimise/maximise animations and Aero Peek.
- Each new appearance control stores its own exact registry backup and restores only the value it changed.
- Removed theme switching from appearance optimisation; Orbit Tune does not change light/dark theme, fonts, ClearType, wallpaper, scaling or global visual-effects masks.
- Kept legacy restore support for exact appearance backups created by v0.23.3.26 and earlier.

## 0.23.3.26

- Matched WebView2's native startup surface to Orbit Tune's dark background to eliminate the grey opening flash.
- Removed the floating planet from the account heading and simplified its vertical spacing.
- Replaced the account benefit ticks with quiet separators and the connected-account tick with a status dot.
- Enlarged and respaced the system specification rows to use the overview panel more effectively.
- Increased the contrast and size of the Active Tweaks reversibility message.

## 0.23.3.25

- Removed stretched percentage labels from the live graph while retaining its guide lines.
- Removed duplicate CPU, GPU and RAM readings from the system overview.
- Promoted the managed-setting count to a clearer `Active Tweaks` summary at the top of the system panel.

## 0.23.3.24

- Aligned the Quick actions panel exactly with the performance monitor.
- Reduced graph noise with a wider moving average and a calmer minimum scale.
- Replaced Quick actions with a live system overview containing usage, hardware and active-change information.
- Rebuilt the chart with clean percentage guides, twelve averaged data points and a restrained line.

## 0.23.3.23

- Reduced the account popover and sidebar account card to a compact middle size.
- Preserved the cleaner plan-card layout and the improved login screen proportions.
- Combined the login design with a clearer signed-in plan selector, redeem field and single Stripe checkout action.
- Replaced the oversized OAuth confirmation with a compact auto-closing page using the real Orbit Tune logo.
- Removed the decorative Updates section and replaced it with a practical Quick actions panel beside a narrower monitor.
- Smoothed the live graph, added an adaptive percentage scale, soft area fill and a clear current-value marker.

## 0.23.3.22

- Redesigned the browser OAuth completion page as a full branded success/error experience.
- Enlarged account typography, form controls, plan cards and account-menu text for comfortable reading.
- Replaced placeholder provider characters with recognisable full-colour Google and Discord logos.
- Rebuilt the account popover with clearer hierarchy and labelled, self-recovering busy states.
- Replaced the stray Orbit Labs login caption with a useful Windows 11 compatibility label.

## 0.23.3.21

- Automatically refreshes access after Stripe Checkout completes in the system browser.
- Added a manual **Refresh access after payment** control to the signed-in plan screen.

## 0.23.3.20

- Enabled Stripe Managed Payments for monthly and yearly sandbox Checkout sessions.
- Returned successful, cancelled and portal visits to the live Orbit Tune homepage.
- Replaced customer-facing Premium wording with clearer Monthly plan, Yearly plan and Lifetime Access labels.
- Prepared the signed-in account menu and access refresh flow for the first end-to-end sandbox purchase.

## 0.23.3.19

- Hardened Stripe Checkout, Customer Portal and webhook endpoints for test-mode subscriptions.
- Protected Lifetime Premium entitlements from being replaced when Stripe prepares a customer.
- Blocked duplicate paid subscriptions and checkout attempts from lifetime accounts.
- Added clearer server error messages and explicit no-cache responses for billing operations.
- Updated Supabase deployment guidance for current publishable keys and legacy JWT verification.

## 0.23.3.18

- Replaced the internal `complimentary` wording with the clearer **Lifetime Premium** label and improved account-card typography.
- Hid **Manage billing** for complimentary accounts; it now appears only for active monthly or yearly Stripe plans.

## 0.23.3.17

- Added a branded account-checking screen so the working dashboard never flashes before login or entitlement verification completes.
- Added an explicit signed-in account strip to the Premium screen and fixed hidden social-login controls remaining visible after successful OAuth.

## 0.23.3.16

- Locked **Optimise Windows appearance** to six named, exactly backed-up values: dark app/system theme, transparency, taskbar animation, Aero Peek and window animation.
- Removed the final fallback that guessed or deleted Windows appearance values when no Orbit backup existed; fonts, ClearType, scaling, wallpaper, accent colour, icons and taskbar pins are never changed by this control.
- Enforced Premium access: closing the paywall now enters locked Preview mode instead of exposing working controls.
- Added authenticated, server-authoritative redeem codes with hashed code storage, atomic usage limits and complimentary entitlements.
- Configured the redeem endpoint for current Supabase publishable keys: legacy gateway JWT verification is off while the function still verifies every bearer token with `auth.getUser()`.

## 0.23.3.15

- Hardened **Optimise Windows appearance** to a strict four-setting allow-list: transparency, taskbar animation, Aero Peek and window animation only.
- Removed the generic per-user system-parameter refresh that could reapply unrelated damaged font or wallpaper state from an older build.
- Moved the exact appearance backup to the current Windows user's Orbit Tune data so accounts cannot share or restore another user's appearance state.

## 0.23.3.14

- Added Discord as a first-class system-browser OAuth login alongside Email and Google, using the existing PKCE loopback return flow.
- Set the launch pricing to **£5.99 monthly** or **£39.99 yearly** throughout the account interface and deployment guide.
- Included the 10-pixel sidebar navigation adjustment from 0.23.3.13 to reduce the gap above the account card.

## 0.23.3.13

- Lowered the main sidebar navigation by 10 pixels to reduce the oversized empty gap above the bottom-left account card.

## 0.23.3.12

- Made the branded account screen the default launch destination whenever no valid encrypted session is available.
- Kept Preview mode as the explicit way to inspect the app without signing in, while preventing the close button from silently bypassing the login screen.

## 0.23.3.11

- Connected the account client to the live Orbit Tune Supabase project using its client-safe project URL and publishable key.
- Kept Premium enforcement disabled until the authentication, entitlement and Stripe test checklist passes.

## 0.23.3.10

- Added the Orbit account foundation with a compact bottom-left account card and a branded sign-in / sign-up experience.
- Added email/password and system-browser Google PKCE flows through Supabase, with refresh tokens encrypted to the current Windows user.
- Added read-only Preview mode and a second authoritative Premium check in the WPF bridge before any PowerShell or native control executes.
- Added £4.99 monthly and £30 yearly Stripe Checkout routes, Customer Portal support, verified webhook entitlement syncing and a locked-down Supabase RLS schema.
- Kept Premium enforcement disabled in the placeholder development configuration until the live Supabase and Stripe test checklist passes.
- Renamed the feature to **Orbit Game Mode** and extended it into an automatic, temporary game-session controller.
- Added lightweight supported-game monitoring that continues while Orbit Tune is minimised.
- Temporarily raises detected games to Above Normal priority without overriding an existing higher priority.
- Pauses OneDrive, Wallpaper Engine, Windows Search indexing and supported optional capture apps only when they were already running, then restores them when the game closes.
- Temporarily assigns detected game executables to the Windows high-performance GPU and restores their exact previous per-game preference.
- Creates session-only DSCP 46 QoS policies for detected game executables when Windows exposes QoS support, then removes only those session policies.
- Restores the active session when Orbit Game Mode is disabled, the app closes or Orbit Tune recovers an interrupted session.
- Kept browsers, launchers, security controls and permanent caution tweaks outside automatic Orbit Game Mode.
- Replaced native white game-profile checkboxes with compact purple Orbit checkboxes.
- Kept missing AMD bridge and retry errors inside the AMD section instead of opening a disruptive modal.
- Fixed development builds failing to find a successfully compiled AMD helper in the source tree, and now copies it into existing Debug/Release output folders.
- Added ten individually reversible NVIDIA driver controls with live state readout, a shared exact baseline, verification after every change and automatic rollback on failure.
- Updated NVIDIA wording and launch actions around the modern NVIDIA App while retaining Profile Inspector only as the underlying verified driver-profile bridge.
- Audited a current competitive-Windows guide against Orbit Tune and added a direct Dynamic Lighting settings control beside the existing Focus / Do Not Disturb control.
- Kept local-account conversion, blanket service disabling, global notification shutdown and preference-only desktop changes out of automatic optimisation.
- Kept NVIDIA Ultra Low Latency Mode out of the global profile because supported games such as VALORANT should use NVIDIA Reflex; driver-level Ultra remains a per-game fallback for games without Reflex.
- Extended Network Pack with supported PME, Gigabit Lite, link-state logging and reduce-speed-on-power-down controls while retaining exact restoration.
- Added a reversible Wi-Fi Gaming Profile that appears only for the active wireless default-route adapter and applies only vendor-exposed controls such as No SMPS, lowest roaming, packet coalescing, U-APSD, background scanning, transmit power and supported 6 GHz preferences.

## 0.23.3.9

- Renamed the active-adapter power-saving card to the clearer **Network Pack** label.
- Added a separate Windows Caution Tweaks section that is never included in Performance Mode.
- Added explicit confirmations and exact restore paths for Memory Integrity, Multiplane Overlay and Large Send Offload tests.
- Added installed anti-cheat detection to strengthen Memory Integrity warnings without making unsupported compatibility claims.
- Added a per-game fullscreen optimisation testing entry through the existing backed-up game profile manager.
- Rejected opaque mitigation, memory, service and interrupt-routing bundles whose exact effects cannot be explained and restored.

## 0.23.3.8

- Removed the BIOS / Hardware feature completely, including its sidebar entry, dashboard promotion, firmware window, PowerShell module and bundled bridge placeholders.
- Replaced the dashboard BIOS promotion with a useful active Ethernet / Wi-Fi optimisation card.
- Kept generic hardware detection used by the dashboard and hardware-aware optimisations.

## 0.23.3.7

- Removed Performance Lab from the main sidebar to keep Orbit Tune approachable for non-technical users.
- Moved Startup App Manager and Storage Health into Cleaner / Health and kept Internet Test as a focused Network tool.
- Suppressed generic success popups after opening focused native tools; the requested window now opens directly.
- Moved Backup / Restore into the normal Tools list and removed the separate Recovery heading.
- Clarified that Network controls target the active Ethernet or Wi-Fi adapter and skip unsupported driver options.
- Replaced the Cleaner tick with a quieter circular selection indicator and tightened the upper sidebar spacing.
- Expanded Rocket League's recognised competitive settings while preserving the existing resolution exactly and retaining dynamic arena lighting required for correct rendering.

## 0.23.3.6

- Fixed Counter-Strike 2 restore when Orbit created its own cfg and therefore had no original file to back up; switching the profile off now removes only `orbit_tune_esports.cfg`.
- Changed Performance Mode detection so an old backup file alone cannot make the dashboard show it as active; the applied Game Mode and capture state must also still match.
- Preserved persistent managed state across upgrades so genuinely active changes remain visible and safely restorable.

## 0.23.3.5

- Reserved a protected lower plot area so the dashboard telemetry graph no longer crowds or overlaps its time labels.
- Replaced the overshooting chart curve with bounded smoothing and clamped telemetry values to the valid 0–100% range.

## 0.23.3.4

- Removed the SysMain disable option because it has no consistent gaming benefit and can slow application or game loading.
- Removed the location-tracking apply option because it has no gaming benefit and can lock Windows location controls behind a misleading managed-device banner.
- Kept the internal legacy location restore function so an affected existing installation can be repaired once without exposing another permanent UI control.
- Removed the stale hidden location card that was present in page data but never rendered by the current Debloat catalogue.

## 0.23.3.3

- Removed the full-screen success popup after a Cleaner scan; results now update in place.
- Fixed Rocket League's broken rendering by removing the unsafe `DynamicLights=False` edit.
- Rocket League now changes only recognised existing switches, preserves arena lighting and resolution, and removes the gameplay FPS cap.
- Known gameplay-limit fields are now set to their documented unlimited value instead of imposing Orbit Tune FPS caps; uncertain fields are left untouched.
- Added regression fixtures for Rocket League arena lighting, resolution preservation and uncapped FPS, plus Fortnite schema safety and uncapped FPS.
- Added post-write Rocket League verification with automatic backup rollback on failure.
- Hardened all INI and quoted-config edits so Orbit never invents missing game sections or stale setting keys.
- Added close-game guards to Fortnite, Apex Legends and VALORANT profiles.
- Corrected the BO7 NVIDIA profile to use the requested DLSS Transformer Balanced mode and roll back a file when verification fails.
- Reduced the CS2 cfg to supported FPS commands without changing networking or gamma.
- Removed invasive Discord private-settings edits and preserved voice, overlay, clips and acceleration choices.
- OBS now changes only process priority; encoder, output mode, recording quality, replay buffer, bitrate, resolution, scenes and audio are preserved.
- Browser profiles no longer disable hardware acceleration and restore that value if an older Orbit build changed it.
- AMD controls now show only capabilities confirmed by the installed driver and expose the real ADLX failure code instead of filling the page with dead switches.

## 0.23.3.2

- Added a reversible Windows appearance toggle limited to transparency, taskbar/Aero Peek and window animations.
- Preserved ClearType, font smoothing, font gamma, text scaling and contrast; removed old restore code that could delete font-rendering values.
- Fixed the Cleaner action bar appearing in the middle of the category list.
- Fixed the AMD bridge MSVC build failure caused by a helper name colliding with AMD's `adlx` namespace.
- Added detected AMD Radeon controls directly to the GPU page using documented ADLX APIs.
- Added individual exact restore points for supported AMD toggles; Anti-Lag remains game controlled.
- Added safe driver cap, sync, AA, tessellation, scaling and frame-generation override controls.
- Rebuilt Clean-up / Health as a scan-first selectable Cleaner plus non-destructive Health checks.
- Excluded unsafe power/clock hacks, Crash Defender and External Events changes, Prefetch clearing and installer-cache deletion.
- Converted persistent Apply actions to reversible toggles with Orbit-managed state markers.
- Fresh installs now show all Orbit-managed controls off until Orbit Tune changes them.
- Added reversible power-plan and maximum-refresh controls.
- Refreshed pop-ups, Settings and the integrated window rail.
- Removed duplicate profile headings and acronym pills; added missing profile icons.
- Fixed duplicate action-result pop-ups.
- Corrected GPU MSI mode to preserve the driver message limit, target the discrete GPU and apply reversible High interrupt priority.

## 0.23.2.2

- Removed the dashboard Quickstart panel and expanded the live performance graph.
- Improved dashboard card spacing and rebuilt the native title bar.
- Added bundled vector identities to supported game and application profiles.
- Kept the Orbit-specific command-row controls and reversible setting flows.
- Fixed the WPF title-bar markup so the Windows build compiles.
- Changed GitHub Actions to build the current repository instead of downloading an obsolete source archive.
