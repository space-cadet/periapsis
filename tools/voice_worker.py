"""One private pipe per game. Send mono PCM to Godot without writing audio files."""
import base64
import json
import sys
from pathlib import Path

import numpy as np
import onnxruntime as rt
from kokoro_onnx import Kokoro

folder = Path(__file__).resolve().parents[1] / "Builds/voices"
options = rt.SessionOptions()
options.intra_op_num_threads = 3
options.inter_op_num_threads = 1
options.add_session_config_entry("session.intra_op.allow_spinning", "0")
session = rt.InferenceSession(str(folder / "kokoro-v1.0.int8.onnx"), options, providers=["CPUExecutionProvider"])
engine = Kokoro.from_session(session, str(folder / "voices-v1.0.bin"))
for line in sys.stdin:
    message = json.loads(line)
    try:
        voice = message["voice"]
        audio, rate = engine.create(message["text"], voice=voice,
                                    lang="en-gb" if voice.startswith("b") else "en-us")
        pcm = (np.clip(audio, -1, 1) * 32767).astype("<i2").tobytes()
        data = base64.b64encode(pcm).decode("ascii")
        print(message["id"], rate, data, flush=True)
    except Exception:
        print(message["id"], 0, "error", flush=True)
