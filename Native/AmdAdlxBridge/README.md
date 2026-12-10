# Orbit Tune AMD ADLX bridge

This small native helper lets the WPF app read and apply supported AMD Radeon global 3D settings through AMD's public **ADLX SDK** instead of writing undocumented driver power-management registry values.

The build script downloads the pinned AMD GPUOpen ADLX SDK v1.5 source and compiles the helper on Windows with CMake/MSVC. The resulting `OrbitTune.AmdBridge.exe` is copied to `Tools/AMD` and included in Orbit Tune's published output.

Supported settings include RSR, AFMF, FSR override/frame-generation override (when exposed by the installed driver), Boost, Chill, Image Sharpening, Enhanced Sync, FRTC, AA mode, morphological AA, anisotropic filtering, vertical refresh behaviour and tessellation. Anti-Lag is intentionally left to each game and AMD Software.

Orbit Tune intentionally does **not** change GPU clocks, voltage, fan curves, power limits, Resizable BAR or VRAM frequency. Those are hardware-specific tuning controls rather than universal driver preferences.
