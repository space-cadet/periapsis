# Development assumptions

Target CPH2661, Snapdragon 7+ Gen 3, Adreno 732, 12 GB physical RAM, 2772 × 1240 AMOLED. Source [OnePlus](https://www.oneplus.in/nord-4/specs) and owner screenshot.

Selected Godot 4.8 standard Apple Silicon edition, GDScript and Mobile renderer. Mac first, Android export later. Official arm64 ZIP verified against release SHA-256 and macOS code signature. Editor installed at ~/Applications/Godot.app (139 MiB). No export templates downloaded. See README for the launcher. Android SDK inventory exists but target export requirements need checking before T2b.

Measure frame times on the phone at launch and after 30 minutes. Aim for 60 fps at around 1800 × 806 internal resolution. Compare a 30 fps quality mode. Record frame time spikes, memory, temperature and battery drain. These are targets awaiting device tests.

## Small offline test build

While disk space is constrained, use the self-contained Three.js 0.179.1 prototype and Android WebView wrapper. The vendored CommonJS distribution and MIT licence came from the existing local installation. No network dependency at runtime. The earlier Unity proposal has been superseded by Godot. The hand-built APK uses JDK 21, SDK platform 35, build-tools 36.0.0 and an existing local debug signing key. See README.md. Check actual SDK compatibility and editor sizes separately for Unity.
