#!/bin/bash
# Keep the Godot editor cache, SDK settings and copied templates local to Builds.
# Per-version build number resets to 0 on each version bump (e.g. 0.8.9-0); Android version/code stays monotonic.
set -euo pipefail
cd "$(dirname "$0")"
base="$PWD/Builds/native"
sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
jdk="${JAVA_HOME:-$(/usr/libexec/java_home -v 21)}"
tools="$sdk/build-tools/36.1.0"
godot="${GODOT:-$HOME/Applications/Godot.app/Contents/MacOS/Godot}"
apk="${ASTERION_APK:-$PWD/Builds/Asterion.apk}"
mkdir -p "$base/templates" "$base/editor_data"
if [ ! -s "$base/templates/android_debug.apk" ]; then
 archive=$(mktemp)
 trap 'rm -f "$archive"' EXIT
 curl -fsSL --retry 2 https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz -o "$archive"
 echo "b8469c093e25fab3b78c8e3e12474cd962550116ba363eac7bb83adc9c730c78  $archive" | shasum -a 256 -c -
 unzip -jo "$archive" templates/android_debug.apk templates/android_release.apk -d "$base/templates"
fi
case "$godot" in
  *.app/Contents/MacOS/Godot) ditto "${godot%/Contents/MacOS/Godot}" "$base/Godot.app" ;;
  *) echo "GODOT must point to the Mac app's Contents/MacOS/Godot" >&2; exit 1 ;;
esac
editor="$base/Godot.app/Contents/MacOS/Godot"
codesign --verify "$base/Godot.app"
touch "$base/_sc_"
cat > "$base/editor_data/editor_settings-4.8.tres" <<SETTINGS
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$sdk"
export/android/java_sdk_path = "$jdk"
export/android/debug_keystore = "$HOME/.android/debug.keystore"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
SETTINGS
stage=$(mktemp -d "$base/project.XXXXXX")
trap 'rm -rf "$stage"' EXIT
cp game/*.gd game/*.tscn game/asterion.svg "$stage/"
cp -R game/audio "$stage/audio"
cp game/project.godot "$stage/project.godot"
# Add the small Keystore bridge to a temporary copy before Godot signs it.
mkdir "$stage/vault"
platform="$sdk/platforms/android-36/android.jar"
"$jdk/bin/javac" --release 11 -classpath "$platform" -d "$stage/vault" native/StationVault.java native/StationVoice.java
"$tools/d8" --min-api 24 --lib "$platform" --output "$stage/vault" "$stage/vault/org/periapsis/asterion/"*.class
cp "$base/templates/android_debug.apk" "$stage/vault/android_debug.apk"
(cd "$stage/vault" && mv classes.dex classes14.dex && zip -q android_debug.apk classes14.dex)
sed 's@../Builds/native/templates/android_debug.apk@vault/android_debug.apk@g;s@../Builds/native/templates/@../templates/@g'  game/export_presets.cfg > "$stage/export_presets.cfg"
# Preserve the original GLBs for the runtime loader, bypassing editor scene import.
for file in game/*.glb; do cp "$file" "$stage/$(basename "$file" .glb).bytes"; done
models=(pip skitter window_garden orbital_operative anya mpfb_anya crew_engineer crew_security crew_scientist supply_cabinet rifle pistol mag_tool drill_drone breach_attacker breach_attacker_flanker breach_attacker_marksman breach_attacker_prowler organic_hunter exoskeleton exo_dock_rack exo_tool_hand exo_tool_drill exo_tool_pincer exo_tool_welder exo_tool_cutter cargo_crate_stack pipe_manifold atrium_pillar atrium_light_fixture atrium_bench info_kiosk atrium_planter atrium_reception_desk holo_starmap_table cargo_crane_hoist wall_signage_frame med_bay_pod welder_bot ammo_pack_rifle ammo_pack_pistol medkit_pack corridor_bay airlock_door lab_bench containment_pod breaker_panel gravity_console shuttle orbital_gate range_target nav_buoy bay_door asterion_exterior cockpit_interior asteroid_cluster comm_satellite teleport_terminal hangar_collar human_interceptor human_freighter human_corvette human_recon_drone alien_dart alien_weaver alien_monolith alien_sentinel_pod human_shotgun human_railgun human_smg human_grenade ship_autocannon ship_rail_turret ship_missile_pod alien_shard_carbine alien_plasma_pistol alien_arc_lance alien_void_blade alien_singularity_orb alien_beam_emitter alien_plasma_mortar)
for asset in "${models[@]}"; do
 cp "art/$asset/$asset.glb" "$stage/$asset.bytes"
done
planets=(earth_albedo.jpg earth_clouds.png earth_night.jpg moon_albedo.jpg moon_bump.jpg)
for p in "${planets[@]}"; do
 stem="${p%.*}"
 cp "art/planets/$p" "$stage/planet_$stem.bytes"
done
surfaces=(atrium_floor_albedo.jpg atrium_floor_norm.png atrium_floor_rough.jpg atrium_wall_albedo.jpg atrium_wall_norm.png atrium_wall_rough.jpg bulkhead_rib_albedo.jpg bulkhead_rib_norm.png bulkhead_rib_rough.jpg deck_grate_albedo.jpg deck_grate_norm.png deck_grate_rough.jpg)
for s in "${surfaces[@]}"; do
 stem="${s%.*}"
 cp "art/_textures/$s" "$stage/surface_$stem.bytes"
done
"$editor" --headless --path "$stage" --import
"$editor" --headless --path "$stage" --export-debug Android "$stage/Asterion.apk"
"$tools/apksigner" verify --verbose "$stage/Asterion.apk"
analyzer="$sdk/cmdline-tools/latest/bin/apkanalyzer"
"$analyzer" apk summary "$stage/Asterion.apk"
test "$("$analyzer" manifest application-id "$stage/Asterion.apk")" = org.periapsis.asterion
unzip -Z1 "$stage/Asterion.apk" > "$stage/entries"
grep -Fx 'classes14.dex' "$stage/entries"
for clip in score air breath step lift clank scuttle; do grep -Fx "assets/audio/$clip.bytes" "$stage/entries"; done
grep -Fx 'lib/arm64-v8a/libgodot_android.so' "$stage/entries"
for asset in hold oxygen locker spar "${models[@]}"; do
 grep -Fx "assets/$asset.bytes" "$stage/entries"
done
for p in "${planets[@]}"; do
 stem="${p%.*}"
 grep -Fx "assets/planet_$stem.bytes" "$stage/entries"
done
for s in "${surfaces[@]}"; do
 stem="${s%.*}"
 grep -Fx "assets/surface_$stem.bytes" "$stage/entries"
done
mv "$stage/Asterion.apk" "$apk"
ls -lh "$apk"
