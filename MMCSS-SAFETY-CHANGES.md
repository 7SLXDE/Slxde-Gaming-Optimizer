# Multimedia scheduling safety change

Removed the two active MMCSS optimisation controls from the Network screen, function allowlist, PowerShell implementation and console menu. The Windows-defaults action no longer calls old MMCSS restore routines (which could otherwise overwrite values). No automatic MMCSS repairs or default-value assumptions were introduced.

Retained read-only MMCSS diagnostics in `Modules/ResearchAdditions.ps1` and registry export in `Modules/BackupRestore.ps1`.

**Important:** This change prevents the identified MMCSS writes in this source version. It does not prove that an earlier version caused the original playback fault, or guarantee that no other, indirect media issue is possible. This patch has not been built or run on Windows. Existing systems may retain changes from older builds; this release deliberately does not silently rewrite those settings.
