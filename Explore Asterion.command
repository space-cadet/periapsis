#!/bin/bash
cd "$(dirname "$0")" || exit 1
exec "./Play Periapsis.command" res://atrium.tscn "$@"
