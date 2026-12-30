#!/usr/bin/env bash
set -euo pipefail

TAG="${1:-run}"
OUT_DIR="Builds"
OUT_JSON="$OUT_DIR/bench-${TAG}.json"
PKG="org.periapsis.asterion"
mkdir -p "$OUT_DIR"

resolve_tid() {
  adb devices -l | awk '/CPH2661/{for(i=1;i<=NF;i++) if($i~/^transport_id:/){sub("transport_id:","",$i); print $i; exit}}'
}

TID="$(resolve_tid || true)"
if [[ -z "$TID" ]]; then
  ADDR="$(adb mdns services 2>/dev/null | awk '/_adb-tls-connect\._tcp/{print $NF; exit}' || true)"
  if [[ -n "$ADDR" ]]; then
    adb connect "$ADDR" || true
    sleep 1
    TID="$(resolve_tid || true)"
  fi
fi

if [[ -z "$TID" ]]; then
  echo "ERROR: OnePlus Nord 4 (CPH2661) not connected via ADB." >&2
  adb devices -l >&2
  exit 1
fi

echo "Using transport_id=$TID for tag=$TAG"
START_TEMP="$(adb -t "$TID" shell "cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null || dumpsys battery | awk '/temperature/{print \$2; exit}'" | tr -d '\r')"
START_BAT="$(adb -t "$TID" shell "dumpsys battery | awk '/level/{print \$2; exit}'" | tr -d '\r')"

adb -t "$TID" shell "run-as $PKG sh -c 'mkdir -p files && rm -f files/bench-report.json && touch files/run-bench.flag'"
adb -t "$TID" shell "dumpsys gfxinfo $PKG reset" >/dev/null || true
adb -t "$TID" shell "am force-stop $PKG"
adb -t "$TID" logcat -c
adb -t "$TID" shell "am start -W -n $PKG/com.godot.game.GodotAppLauncher"

FOUND=0
for _i in $(seq 1 120); do
  if adb -t "$TID" logcat -d -s 'godot:*' | grep -q '\[BENCH\] COMPLETE'; then
    FOUND=1
    break
  fi
  sleep 1
done

END_TEMP="$(adb -t "$TID" shell "cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null || dumpsys battery | awk '/temperature/{print \$2; exit}'" | tr -d '\r')"
END_BAT="$(adb -t "$TID" shell "dumpsys battery | awk '/level/{print \$2; exit}'" | tr -d '\r')"
GFX_TMP="$(mktemp)"
adb -t "$TID" shell "dumpsys gfxinfo $PKG" > "$GFX_TMP" || true

if [[ "$FOUND" -eq 1 ]]; then
  RAW_TMP="$(mktemp)"
  adb -t "$TID" shell "run-as $PKG cat files/bench-report.json" > "$RAW_TMP"
  python3 - "$RAW_TMP" "$GFX_TMP" "$OUT_JSON" "$TAG" "$START_TEMP" "$END_TEMP" "$START_BAT" "$END_BAT" <<'PY'
import json, sys, pathlib
raw_p, gfx_p, out_p, tag, st, et, sb, eb = sys.argv[1:]
data = json.loads(pathlib.Path(raw_p).read_text())
data["tag"] = tag
data["start_temp_raw"] = st
data["end_temp_raw"] = et
data["start_battery_pct"] = sb
data["end_battery_pct"] = eb
gfx = pathlib.Path(gfx_p).read_text(errors="replace")
data["gfxinfo_summary"] = [l for l in gfx.splitlines() if any(k in l for k in ("Total frames", "Janky frames", "50th", "90th", "95th", "99th"))]
pathlib.Path(out_p).write_text(json.dumps(data, indent=2) + "\n")
print(f"\n=== BENCH REPORT: {out_p} (gpu={data.get('gpu')}, temp={st}->{et}, bat={sb}%->{eb}%) ===")
print(f"{'Scene':8s} {'Preset':12s} {'FPS':>6s} {'p50':>6s} {'p95':>6s} {'p99':>6s} {'DC':>5s} {'Tris':>8s} {'VRAM':>7s} {'Res':>10s}")
for s in data.get("stages", []):
    print(f"{s['scene']:8s} {s['preset']:12s} {s['avg_fps']:6.1f} {s['p50_ms']:6.2f} {s['p95_ms']:6.2f} {s['p99_ms']:6.2f} {s['draw_calls_avg']:5d} {s['primitives_avg']:8d} {s['vram_mb']:6.1f}M {s['internal_res']:>10s}")
for line in data["gfxinfo_summary"]:
    print("  gfxinfo:", line.strip())
PY
  rm -f "$RAW_TMP" "$GFX_TMP"
else
  echo "ERROR: Timed out waiting for [BENCH] COMPLETE" >&2
  adb -t "$TID" logcat -d -s 'godot:*' 'AndroidRuntime:E' | tail -n 60 >&2
  rm -f "$GFX_TMP"
  exit 1
fi
