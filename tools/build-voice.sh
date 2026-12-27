#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p Builds
swiftc native/StationVoice.swift -o Builds/StationVoice -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$PWD/native/StationVoice.plist"
