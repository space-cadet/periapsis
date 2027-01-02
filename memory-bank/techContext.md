# Development assumptions

Target CPH2661, Snapdragon 7+ Gen 3, Adreno 732, 12 GB physical RAM, 2772 × 1240 AMOLED. Source [OnePlus](https://www.oneplus.in/nord-4/specs) and owner screenshot.

Selected Godot 4.8 standard Apple Silicon edition, GDScript, **Jolt Physics** (`3d/physics_engine="Jolt Physics"` in `game/project.godot`), and Mobile renderer. Official arm64 ZIP verified against release SHA-256 and macOS code signature. Editor installed at ~/Applications/Godot.app (139 MiB). See README for both Mac launchers. Project-wide physics direction targets full desktop parity across living and dead bodies; mobile hardware is handled as LOD rather than a design ceiling.

Run `./build-android.sh` to stage a native arm64 Godot debug APK at `Builds/Asterion.apk` (org.periapsis.asterion). The build uses the signed Mac app bundle in self-contained mode, the matching verified 4.8 Android templates, JDK 21, Android SDK platform 36, Build Tools 36.1.0, command-line tools latest and the local Android debug key. It checks signatures, identity, arm64 library, **36 model files** (4 `game/` hold GLBs + 32 `art/` GLBs including `hangar_collar` and `mpfb_anya`), **5 2K planetary maps** (`planet_*.bytes`), and 7 audio clips under `assets/audio/`. The staged project starts atrium.tscn and includes the Blender GLBs, planetary maps, and PCM audio as raw `.bytes` for runtime loading. Current export preset: Asterion 0.8.8-10, Android version code 39. Versioning convention: the per-version build suffix resets to `0` on every version bump (e.g., `0.8.9-0`, `0.8.9-1`), while Android `version/code` increments monotonically so `adb install -r` upgrades in place.

Measure frame times on the phone at launch and after 30 minutes. Aim for 60 fps at around 1800 × 806 internal resolution. Compare a 30 fps quality mode. Record frame time spikes, memory, temperature and battery drain. These are targets awaiting device tests.

## Small offline test build

While disk space is constrained, use the self-contained Three.js 0.179.1 prototype and Android WebView wrapper. The vendored CommonJS distribution and MIT licence came from the existing local installation. No network dependency at runtime. The earlier Unity proposal has been superseded by Godot. The hand-built APK uses JDK 21, SDK platform 35, build-tools 36.0.0 and an existing local debug signing key. See README.md. Check actual SDK compatibility and editor sizes separately for Unity.

## Native checks and baseline

Blender 4.5.3 LTS generates the four GLBs from tools/hold.py. See the [asset pipeline](implementation-details/asset-pipeline.md) for the command and matching collision shapes. The Mac uses those exported models without requiring Blender at launch. MPFB2 (`bl_ext.blender_org.mpfb`, build `20261010`, `83M` + CC0 `makehuman_system_assets_cc0` pack `286M`) is installed for parametric human prototyping alongside bundled Rigify (enabled on demand); `ffmpeg` is available via Homebrew for animation previews.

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

Use voice_turn_test.gd for simulated turns, synthesis_test.gd for real Kokoro synthesis and model_catalog_test.gd for live public pricing. Run those and `station_chat_test.gd` without touch arguments. Run the live catalogue at normal speed because fixed FPS can expire network timeouts. Use `-- --fixture-catalog` for deterministic offline catalogue checks. Use the touch flags above for api_settings_test.gd and residents_touch_test.gd. Synthetic turns do not test microphone access.

### Headless agent checks

Run from the repository root with the live test variables unset for deterministic checks.

```sh
./Play\ Periapsis.command --headless --fixed-fps 90 --script res://tests/pip_agent_test.gd
./Play\ Periapsis.command --headless --fixed-fps 90 --script res://tests/pip_scenarios_test.gd
```

For a paid live run of the second test, supply OPENROUTER_API_KEY and PIP_LIVE_MODEL privately to that process and omit --fixed-fps 90. Accelerating simulation time can expire HTTP requests prematurely. The first test uses the saved Mac credential in live mode. Keep secrets out of commands saved in history, test output, exports and tracked files.

On the Mac, `~deepseek/deepseek-flash-latest` passed immediate escort, a single Mars announcement and escort conditional on lunar gravity. Both escorts waited for a lagging visitor and reached the gallery. The test injects final text and moves the visitor programmatically. Android voice confirmation and these headless [agent scenarios](implementation-details/autonomous-agents.md) establish different things.

## Mac agent experiments

Use Node 22.22 or compatible, the installed sibling checkout at `../super-chat` relative to Periapsis, and Godot at `~/Applications/Godot.app/Contents/MacOS/Godot` or set `GODOT`. Run from the repository root.

```sh
cd agents
npm ci
npm run check
npm test
# Paid headless test followed by a fresh host reading the same trial
export EXPERIMENT_ID=$(uuidgen)
npm run live && RECALL_ONLY=1 npm run live
npm run metrics
# Paid interactive Mac session
npm start
```

Only the host reads OPENROUTER_API_KEY from the repository's ignored .env.local. Defaults are `~deepseek/deepseek-flash-latest` (`ASTERION_REASONING=none`, `max_tokens=1024`), `google/gemma-4-26b-a4b-it` (`ASTERION_FAST_MODEL`) and `~typesafe/jev-latest` (`ASTERION_JEV=1`). Each process allows 40 requests with a 35 s timeout. Aborted calls can still incur charges. See [architecture and results](implementation-details/autonomous-agents.md) and [model benchmarks](implementation-details/model-benchmarks.md).

The ignored `agents/data/calls.jsonl` records request starts and finishes with IDs, provider usage, status and duration. It omits prompts and credentials. Personal files in the same directory contain actual conversation text and measurements. OpenRouter receives recent history from the speaking actor. Set ASTERION_SAVE to select a play history (default `default`). To forget a history, stop the host and remove the corresponding SAVE-pip.jsonl and SAVE-anya.jsonl. Keep the call log for accounting. Test histories have separate names. Never copy this directory into game exports.

## Asterion 0.7.6

Version code 10 installed over code 9 on CPH2661 via adb install -r. Android reported 1318 ms cold launch. Godot 4.8 entered its main loop with Vulkan Forward Mobile on Adreno 732. The signed debug APK includes the window garden, orbital operative and skitter. Headless garden, pilot, atrium, traversal, controls, touch residents, skitter body, lab and hold tests passed. Visual review and sustained phone performance remain open.

## Asterion 0.7.7 and 0.7.8

0.7.7 introduced articulated Pip and stair assistance. The separate watering build `Builds/Asterion-0.7.8.apk` (code 12) installed over 0.7.7 on CPH2661 and entered the Godot main loop. The earlier APK was retained. Launch confirms startup only. Frame pacing with three skitters needs device playtesting.

The Android garden runs locally. For the separate Mac experiment run `FIELDWORK=1 npm test` in `agents/` with scripted replies. In Mac play mode F7 toggles [fieldwork](implementation-details/autonomous-agents.md#self-initiated-fieldwork).

## Asterion 0.7.9–0.7.11

- **0.7.9 (code 13):** Added hybrid `~typesafe/jev-latest` + `~deepseek/deepseek-flash-latest` (`reasoning: none`) + `google/gemma-4-26b-a4b-it` routing, persistent isolated memory (`user://resident-memory-v1.json`), `jev_enabled` toggle, `Clear memories`, and standalone Anya two-gravity studies.
- **0.7.10 (code 14):** Added `game/station_directory.gd` neighborhood awareness (`neighborhood_radius = INF`), dynamic multi-floor guiding (`X` leads to `Y` for Pip & Anya), and initial kinematic gravity speed scaling.
- **0.7.11 (code 15):** Replaced Anya's box model with the 20-joint Blender rig (`tools/anya.py` → `art/anya/anya.glb` → `assets/anya.bytes`, `game/anya_body.gd`), replaced cosmetic gravity tweaks with natural `game/resident_physics.gd` float/tumble/fall/self-right/resume physics across residents, skitters (with standalone `skitter_drives.gd`), 5 Atrium layer-4 props, and bootless Atrium arrival (`boots = false`), plus `CURRENT LIVE STATE` after memory and Jev `unsupported_action` refusal gating.
- Installed signed 29 MB `Builds/Asterion-0.7.11.apk` (code `15`, v2/v3 verified, 9 model `.bytes`) onto CPH2661 (`PID=354`, Vulkan 1.3.128 / Adreno 732, clean `logcat`).
- New verification scripts: `game/tests/anya_body_test.gd`, `game/tests/gravity_physics_test.gd`, `game/tests/jev_agent_test.gd`, `game/tests/neighborhood_gravity_test.gd`, and `agents/test_grounding.mjs` (7/7 live OpenRouter grounding checks). All 24 deterministic suites and live `agents_test.gd` passed (`0` failures). OpenRouter key usage: **\$0.065643** (**\$1.934357** remaining of \$2.00).

## Asterion 0.8.2

Version code 22 adds the station startup and unified terminal, persistent station profile/map/resident directory/journal, categorized sound and debug session recording, alien attacks with individual resident responses, and player and resident health, injury, assistance and recovery. Station saves carry health, medkits, movement and resident state across the atrium and cargo bay; the station autosave is separate from per-scene manual checkpoints. See [station](implementation-details/station.md), [physics](implementation-details/physics.md), [inhabitants](implementation-details/inhabitants.md) and [interactions](implementation-details/interactions.md).

The session report records 13 passing headless regression suites for the health milestone and seven focused suites after the HUD and Settings revisions. Android signature verification passed. The user installed the build on the OnePlus Nord 4 and visually approved it. Some accelerated Godot runs emitted shutdown allocation warnings; those warnings were not reported as gameplay failures.

## Asterion 0.8.3–0.8.5

- **0.8.3 (Supplies):** Finite magazines and reserves, reload audio cues, `med_bay` and `cargo_armory` lockers (`supply_cabinet.glb`), physics-simulated random drops (`ammo_pack_rifle`, `ammo_pack_pistol`, `medkit_pack`) in `game/supplies.gd`, contextual `Y`/`H` prompt (`game/world_prompt.gd`), expanded HUD, 3-slot weapon cycling, 6-wedge radial action wheel (`game/touch.gd`), surface impact VFX/scorch marks, and auto-dismissing `BAY CLEAR` banner.
- **0.8.4 (Intruders):** Autonomous alien perception and tactics across 3 archetypes (`flanker`, `marksman`, `prowler`) in `game/intruder_mind.gd` and `game/breach.gd`, integrating `breach_attacker.glb` and `drill_drone.glb`.
- **0.8.5 (Station Routes + Resident Shot Physics):** East Service Corridor, Research Lab (benches, containment pods, mezzanine, 20-step stair, `lab_supply` locker), Upper Gallery Passage, 4 animated/sealable sliding doors (`game/station_doors.gd`), shared room registry (`game/station_rooms.gd`), updated full map and `Research Lab` routing, and shot impulse on residents (`game/resident_physics.gd`, `game/atrium.gd`).
- **Release & verification:** `Builds/Asterion-0.8.5-25.apk` (`org.periapsis.asterion`, code `25`, `36M`, v2/v3 signed, 18 packaged models) passed 15/15 headless tests and was installed and launched on OnePlus Nord 4 (`CPH2661`, PID `12189`). All changes remain uncommitted alongside the parallel 3D-asset and voice passes.
- **Diagnosed Nord 4 playtest issues (no code changes yet):** (1) single-sphere resident hit detection and 6 m HP tag cutoff, (2) low `8.0/4.0` N·s impulse forcing `FALLING -> RECOVERING`, (3) Zero-G respawn `last_gravity = 3` bug in `game/vitality.gd`, (4) missing shot-awareness in disposition/chat/agent state, and (5) hardcoded breach rift spawns in `game/breach.gd`.
- **Companion reviews & handoffs (2026-12-29):** Four-track audit in [design-audit-2026-12-29](implementation-details/design-audit-2026-12-29.md), 66 verified bugs in [bug-ledger-2026-12-29](implementation-details/bug-ledger-2026-12-29.md), and Phase 1–2 stabilization plan in [refactor-plan-2026-12-29](implementation-details/refactor-plan-2026-12-29.md). Voice handoff from Astra 6.3 (`T25k` Pip original A voice, `T25l` 9 reaction WAVs, `T25m` offline Android Kokoro prototype) in [voice-conversations](implementation-details/voice-conversations.md).

## Asterion 0.8.5 Phase 1 & 0.8.6–0.8.8

- **0.8.5 Phase 1 (`T21g`, build 26):** Implemented Pillars 1–4 plus 5 Nord 4 playtest fixes and regression tests (`combat_design_test.gd`, `integration_design_test.gd`, `routing_design_test.gd`); 35 headless tests + 3 local agent scenarios passed, v2/v3 signed APK. Phase 2 backlog remains open.
- **0.8.6 Station Systems (`T22e`, build 27):** Added `game/station_systems.gd` integrating `breaker_panel.glb` and `gravity_console.glb` for East Wing power and local gravity (`station_systems_test.gd`), verified on Nord 4 (`Builds/Asterion-0.8.6-27.apk`, `36M`).
- **0.8.7–0.8.8 Shuttle Dock & 6-DOF Flight (`T22f`, builds 28–36):** Installed [Builds/Asterion-0.8.8-36.apk](../Builds/Asterion-0.8.8-36.apk) (`40M`, `org.periapsis.asterion`, `versionCode=36`, `versionName=0.8.8`, v2/v3 signed, 4 hold + 30 `art/` GLBs + 5 `planet_*.bytes` + 7 audio `.bytes`) onto Nord 4 (`192.168.0.6:46139`); builds `27`–`35` preserved. See [shuttle-flight](implementation-details/shuttle-flight.md).
- **Verification (build 36, `--fixed-fps 90 --script`):** 7/7 headless suites passed (`shuttle_dock_test.gd -- --touch`, `shuttle_flight_test.gd`, `shuttle_dock_integration_test.gd` touch & desktop, `station_systems_test.gd`, `terminal_test.gd -- --touch`, `controls_test.gd -- --touch`) with zero script, parse, shader, or physics errors (pre-existing `ObjectDB` exit leak warnings only). Shipped in commit `f6901df`.
- **0.8.8-8 (`versionCode=37`, `Builds/Asterion-0.8.8-8.apk`, `40M`, v2/v3 signed):** Calibrated shuttle orientation sensitivity (`0.20–1.50×`, step `0.05`), added angular damping (`0–100%`, default `50%`), touch rotation `8%` deadzone and `1.65` expo curve (`ANGULAR_ACCEL = 0.95`, `BASE_MAX_ANGULAR_SPEED = 1.45`), reorganized `ControlsPanel` into a 3-tab `780 × 610` modal (`Handling`, `Axes`, `HUD & Ship`), reorganized `station_terminal.gd` with framed cards plus `Settings → Shuttle flight` sync and `Sound` `Mute all`/`Reset audio`, added `touch.gd:_exit_tree()` and `api_settings.open()` touch-release hygiene, and relocated `shuttle_dock_terminal` to `(-11.5, 0.0, 13.6)` clearing `med_bay` (`supplies_test.gd` green). `20/20` headless suites passing; installed and cold-launched on OnePlus Nord 4 (`CPH2661`, `192.168.0.6:40045`, `1200 ms`, `PID 8157`).
- **0.8.8-9 (`versionCode=38`, `Builds/Asterion-0.8.8-9.apk`, `42M`, v2/v3 signed, 35 models + 5 2K planets + 7 audio):** Unified Settings UI (`station_terminal.gd` `layer = 24`, `api_settings.gd` `layer = 30`) with `Graphics` presets (`Performance`/`Balanced`/`High`, MSAA `Off/2×/4×`, Render scale `75–100%`, Shadows `Off/Standard/Orbital 4-Split`), 3 Flight HUD views (`TACTICAL`/`CLASSIC`/`MINIMAL`), `ChaseView` (`KEY_P`), Approach Auto-Dock (`KEY_E`), Phase B hero orbital GLBs (`asterion_exterior` v3, `orbital_gate` v2, `comm_satellite` v2, new `hangar_collar` v1 with CYAN-up / AMBER-down / RED-port / GREEN-stbd roll cues), decal-free 1K hull trim sheet + glTF `Factor = 1.0` `baseColorFactor` fix, 2K seamless planet maps (Rodrigues clouds, Antarctica night mask, `textureSize(bump_tex, 0)`), and 42 m asymmetric funnel (`z = -31.0`). `14/14` headless suites passed (`0` failures); installed and cold-launched on OnePlus Nord 4 (`CPH2661`, `668 ms`, `PID 30321`, Vulkan 1.3.128 / Adreno 732, clean `logcat`).
- **0.8.8-10 (`versionCode=39`, `Builds/Asterion-0.8.8-10.apk`, `43M`, v2/v3 signed, 36 models + 5 2K planets + 7 audio):** Added on-device 9-stage graphics benchmark harness & live Perf HUD (`game/perf_bench.gd`, `tools/run_android_bench.sh`, `Settings → Graphics → Perf HUD / Run benchmark`), decimated `skitter.glb` (`26,464 → 10,824 tris`, `446.6 → 215.7 KB`, 32 meshes intact, dorsal 4-way seam gaps fixed), decimated `mpfb_anya.glb` clothing-only (`67,254 → 42,601 tris`, `3,821.1 → 2,375.9 KB`, `teeth_base` dropped, `shoes01_normal` purged, `53` bones + `4` looping clips), and swapped Anya in `game/residents.gd` onto `game/humanoid_body.gd` (with `LOOP_LINEAR` + rest-relative gaze fix). `20/20` headless tests passed (plus `8/8` post-fix re-run).
  - **Nord 4 A/B Benchmark (`Adreno 732`, `Builds/bench-baseline.json` vs `Builds/bench-after-0.8.8-10.json`):** `atrium` Balanced `527→520 DC`, `796k→775k tris` (`+9.3M VRAM` from 53-bone `mpfb_anya`); `hold` jumped **`30.0→45.2 fps`** (`1,162→1,138 DC`, `1.33M→1.30M tris` Perf; `1.66M→1.64M tris` Balanced/High); `orbit` held `286–287 DC`, `164k–242k tris`, `413–511M VRAM`. `gfxinfo` GPU 99th percentile was **`2 ms`** while OxygenOS vsync paced frames at `45/60/90 Hz` (`11.11`/`22.22`/`33.33 ms`) — proving **the real bottleneck is CPU/draw-call overhead in `hold` (`1,119–1,138 DC`, `1.64M tris/frame`) rather than Adreno 732 fillrate**.
- **2027-01-01 Jolt Physics, Dynamics Chamber & Unified `MaterialBody` pass (`T12d`):** Switched `game/project.godot` to Jolt Physics, added `game/physics_chamber.gd` (`05 / DYNAMICS CHAMBER`) and `game/active_humanoid.gd` (16-body active-muscle MPFB2 prototype), and refactored dynamic bodies/actors onto `MaterialBody` scene groups (`material_rigid`/`material_actor`). `11/11` headless Godot 4.8 suites passed (including 45 assertions in `game/tests/physics_chamber_test.gd`); rebuilt signed `Builds/Asterion.apk` (`0.8.8-10`, `versionCode=39`, `76 MB`) and installed/playtested on OnePlus Nord 4 (`CPH2661`).
- **2027-01-01 Spacecraft & Weaponry Integration (`T28a`–`T28d`, commits `f024d44`, `d856418`, `951a2a5`):** Wired 12 handheld/utility weapons (`game/weapon_catalog.gd`, `game/throwable_ordnance.gd`, Armory tab), 4 Bay 01 flyable hulls + 3 articulated turrets + external orbital landmarks (`game/ship_catalog.gd`, `shuttle_dock.gd`, `shuttle_course.gd`), and active Jolt orbital encounters (`game/orbital_encounters.gd` → Atrium `toggle_breach()`). Added headless suites `game/tests/weapon_armory_test.gd`, `game/tests/fleet_hardpoints_test.gd`, and `game/tests/orbital_encounters_test.gd` (run **sequentially** on 8 GB M2 Mac — concurrent headless Jolt instances cause physics settle starvation). Staged all 22 new GLBs into `build-android.sh` (`81` unique `art/` GLBs, `85` total `.bytes` models); built & v2/v3-verified signed `Builds/Asterion.apk` (`90M`, `org.periapsis.asterion`, `0.8.8-10` / `versionCode=39`). Physical OnePlus Nord 4 `perf_bench.gd` check (`tools/run_android_bench.sh`) pending device attachment.
