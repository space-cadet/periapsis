#!/bin/bash
cd "$(dirname "$0")" || exit 1
exec "${GODOT:-$HOME/Applications/Godot.app/Contents/MacOS/Godot}" --path "$PWD/game" "$@"
