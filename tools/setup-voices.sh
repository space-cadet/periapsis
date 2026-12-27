#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Builds/voices
cd Builds/voices
uv venv --python 3.13 env
uv pip install --python env/bin/python kokoro-onnx==0.5.0
for asset in kokoro-v1.0.int8.onnx voices-v1.0.bin; do
  curl -fsSL --retry 2 "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/$asset" -o "$asset"
done
shasum -a 256 -c <<'HASHES'
6e742170d309016e5891a994e1ce1559c702a2ccd0075e67ef7157974f6406cb  kokoro-v1.0.int8.onnx
bca610b8308e8d99f32e6fe4197e7ec01679264efed0cac9140fe9c29f1fbf7d  voices-v1.0.bin
HASHES
