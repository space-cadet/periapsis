# Development assumptions

Target CPH2661, Snapdragon 7+ Gen 3, Adreno 732, 12 GB physical RAM, 2772 × 1240 AMOLED. Source [OnePlus](https://www.oneplus.in/nord-4/specs) and owner screenshot.

Selected Godot 4.8 standard Apple Silicon edition, GDScript and Mobile renderer. Official arm64 ZIP verified against release SHA-256 and macOS code signature. Editor installed at ~/Applications/Godot.app (139 MiB). See README for both Mac launchers.

Run `./build-android.sh` to stage a native arm64 Godot debug APK at `Builds/Asterion.apk` (org.periapsis.asterion). The build uses the signed Mac app bundle in self-contained mode, the matching verified 4.8 Android templates, JDK 21, Android SDK platform 36, Build Tools 36.1.0, command-line tools latest and the local Android debug key. It checks signatures, identity, arm64 library and the four model files. The staged project starts atrium.tscn and includes the Blender GLB files as raw .bytes for GLTFDocument. Use the script to reproduce this layout.

Measure frame times on the phone at launch and after 30 minutes. Aim for 60 fps at around 1800 × 806 internal resolution. Compare a 30 fps quality mode. Record frame time spikes, memory, temperature and battery drain. These are targets awaiting device tests.

## Small offline test build

While disk space is constrained, use the self-contained Three.js 0.179.1 prototype and Android WebView wrapper. The vendored CommonJS distribution and MIT licence came from the existing local installation. No network dependency at runtime. The earlier Unity proposal has been superseded by Godot. The hand-built APK uses JDK 21, SDK platform 35, build-tools 36.0.0 and an existing local debug signing key. See README.md. Check actual SDK compatibility and editor sizes separately for Unity.

## Native checks and baseline

Blender 4.5.3 LTS generates the four GLBs from tools/hold.py. See the [asset pipeline](implementation-details/asset-pipeline.md) for the command and matching collision shapes. The Mac uses those exported models without requiring Blender at launch.

Run the relevant Godot checks from the repository root. Replace layout_test.gd with controls_test.gd for simultaneous movement, firing and fresh-scene restoration.

```sh
./Play\ Periapsis.command --headless --fixed-fps 90 --script res://tests/layout_test.gd -- --touch --test-controls
```

Headless runs check input and simulation. The Mac Metal renderer checks framing and presentation. APK verification checks packaging and signatures. Record phone launch, interaction and sustained performance separately.

On CPH2661, Android reported a 1,019 ms cold launch for 0.5.0. A short sample of 125 presentation intervals averaged 45.1 fps with a median interval of 22.17 ms. Version 0.5.1 reported a 1,353 ms cold launch and started the game loop. These single launches cannot establish a trend. The earlier frame sample predates the expanded layout. Touch latency, sustained frame rates and thermal behavior remain unmeasured.

## Asterion 0.6.0

Android version code 3 installed over 0.5.1 on CPH2661. Android reported a 1,277 ms cold launch and Godot entered its main loop. The [drill](implementation-details/drone-challenge.md), layout and controls tests passed. Use the command above with drill_test.gd. Prefer real time for audio cleanup checks as accelerated headless runs can exit with active WAV playback warnings.

## Asterion 0.7.5

Version code 9 is a signed arm64 debug build installed on CPH2661. The build compiles Java helpers with javac and D8 and adds them to the debug template before export. Internet and microphone permissions support optional cloud replies and on-device English recognition. The phone needs a compatible Android 12+ recognition service. The 0.6.0 device measurements above predate this build.

On Mac, Explore Asterion.command uses Play Periapsis.command to compile the Swift Keychain and [speech](implementation-details/voice-conversations.md) helpers. Run `bash tools/setup-voices.sh` with uv for optional local Kokoro. Its Python environment, voice data and model stay under Builds/voices.

Use voice_turn_test.gd for simulated turns, synthesis_test.gd for real Kokoro synthesis and model_catalog_test.gd for live public pricing. Run those without touch arguments. Use the touch flags above for api_settings_test.gd and residents_touch_test.gd. Synthetic turns do not test microphone access.

### Headless agent checks

Run from the repository root with the live test variables unset for deterministic checks.

```sh
./Play\ Periapsis.command --headless --fixed-fps 90 --script res://tests/pip_agent_test.gd
./Play\ Periapsis.command --headless --fixed-fps 90 --script res://tests/pip_scenarios_test.gd
```

For a paid live run of the second test, supply OPENROUTER_API_KEY and PIP_LIVE_MODEL privately to that process and omit --fixed-fps 90. Accelerating simulation time can expire HTTP requests prematurely. The first test uses the saved Mac credential in live mode. Keep secrets out of commands saved in history, test output, exports and tracked files.

On the Mac, `~deepseek/deepseek-flash-latest` passed immediate escort, a single Mars announcement and escort conditional on lunar gravity. Both escorts waited for a lagging visitor and reached the gallery. The test injects final text and moves the visitor programmatically. Android voice confirmation and these headless [agent scenarios](implementation-details/autonomous-agents.md) establish different things.
