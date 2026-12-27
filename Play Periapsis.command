#!/bin/bash
cd "$(dirname "$0")" || exit 1
if [[ ! -x Builds/StationVault || native/StationVault.swift -nt Builds/StationVault ]]; then
  mkdir -p Builds
  swiftc native/StationVault.swift -o Builds/StationVault || echo "Keychain helper unavailable" >&2
fi
if [[ ! -x Builds/StationVoice || native/StationVoice.swift -nt Builds/StationVoice || native/StationVoice.plist -nt Builds/StationVoice ]]; then
  bash tools/build-voice.sh || echo "Voice input unavailable" >&2
fi
exec "${GODOT:-$HOME/Applications/Godot.app/Contents/MacOS/Godot}" --path "$PWD/game" "$@"
