# Spoken station conversations

## Reuse assessment

Hanyu-Xue's T24 Android engine lives in sibling checkout `hanyu-xue/lib/local-speech`. Its README and `android/src/main/java/com/qog/localspeech/SpeechEngine.kt` describe the Kotlin library, Sherpa-ONNX dependency, model installation, PCM capture, partial transcripts, refinement and synthesis. It runs independently of Expo. Models are app-private. Plan separate installation and storage for Asterion.

Hanyu-Xue T25 uses local Mandarin recognition, Android speech playback and a remote language model. Its phone trial is encouraging. English recognition, voices, concurrent rendering and the Godot binding remain untested. Consult `artifacts/chinese-learn/lib/voice/conversation.ts`, the conversation screen and `lib/chat/src/providers.ts` for turn handling and provider selection. Port the behaviour to the game. The TypeScript tutor and its review format are specific to the learning app.

## English conversation in 0.7.5

Hanyu-Xue compares streaming and refined Mandarin recognition, asks for confirmation on disagreement, speaks via the system voice and resumes listening. Asterion borrows the turn-taking pattern. It uses native English recognition instead of bundling the Mandarin models. Mac uses StationVoice.swift with AVAudioEngine and on-device SFSpeechRecognizer. Android uses StationVoice.java with the on-device SpeechRecognizer through JavaClassWrapper. On Android 13 and later the helper queries installed English models, preferring the device English locale and then US English. If the query stalls it tries the preferred locale after 1.2 seconds. Error 13 can trigger a model download request. Retry after installation. The helpers return partial and final text. Raw microphone audio stays on the device.

voice_input.gd reports readiness, partial text, final text and errors. After Speak, pause or choose Done to finish. Playback ends before the next listening turn. Interrupt stops the current response. Leaving, pausing, losing focus or walking away cancels capture and obsolete replies. Say “stop listening” to end the conversation.

The optional [Mac host](autonomous-agents.md) routes typed and final spoken questions through `~typesafe/jev-latest` + `~deepseek/deepseek-flash-latest` / `google/gemma-4-26b-a4b-it` with private per-actor history, neighborhood awareness, and live physical state. In standalone mode (`0.7.9`–`0.7.11`), `game/station_chat.gd` + `game/jev_agent.gd` run the same two-stage hybrid under OpenRouter, sending isolated per-actor memory (`user://resident-memory-v1.json`, 12 durable + 8 recent, wipeable from Settings) followed by the authoritative `CURRENT LIVE STATE` and neighborhood list. Local Mac requests use Ollama on loopback. Authored fallback covers common questions when inference fails. Both Pip (`assign_pip` with optional `target` and `cancel`) and Anya (`observe`, `lead_to`, `cancel_guide`) execute validated tool calls only; HTTP failures are reported explicitly.

## Models and credentials

`api_settings.gd` remembers provider and model IDs in `user://ai-provider.cfg` (default OpenRouter model `~deepseek/deepseek-flash-latest` via one-time `default_v2` migration, plus `jev_enabled` toggle and a `Clear memories` control). Mac secrets use StationVault.swift and Keychain. Android stores AES-GCM ciphertext in private preferences with keys in Android Keystore. Switching cloud replies off retains credentials. Remove key deletes the selected credential.

Saving an OpenRouter key stores it first, then checks GET /api/v1/key. A rejection leaves the saved key in place. A successful check confirms authentication only. Public model browsing requires no key.

Following Super Chat, model_catalog.gd uses OpenRouter names and multiplies per-token prompt and completion prices by one million. OpenAI estimates come from models.dev in USD per million tokens. Missing rates display as unknown. Catalogue inclusion does not establish account access or chat compatibility.

## Playback and evidence

station_audio.gd sends text to a local Kokoro ONNX worker on Mac and receives mono PCM through a pipe. Defaults are George for Pip and Heart for Anya. Voice choices persist separately. Android and Macs without Kokoro use system speech. Spatial playback and lip sync remain proposals.

Deepak confirmed the Mac conversation worked. Automated checks exercised synthetic turns, cancellation, both Kokoro voices, model discovery and Keychain persistence. A direct OpenRouter directions test took about two seconds. Two short local previews took about 9–10 seconds each during a concurrent Android build. These measure different stages. Ollama failed to load its model and the installed Whisper CPU test took about 96 seconds. Measure unloaded and end-to-end latency separately. Deepak confirmed Android speech and replies from both characters on the Nord 4. Check persistence of the replacement credential after restart and measure sustained playback performance separately.

## Original proposal and future extensions

1. Approach the atrium robot and tap Talk. Request microphone access on demand. Offer authored choices if declined. Use a Godot Android plugin and Gradle integration to run capture and inference off the game thread.
2. Show partial English text. Support automatic turn completion and manual Done. Confirm uncertain transcripts. Stop playback before listening, cancel obsolete replies on interruption, pause or departure, and release the microphone.
3. Supply the selected provider with the actor's role, known places, relevant history, nearby observations and permitted actions. A possible reply is `{"speech":"Shall I show you?","emotion":"helpful","action":"guide_player","destination":"gallery","gesture":"point"}`. Validate through [game rules](interactions.md) before announcing success.
4. Try an English system voice first. Evaluate Kokoro with English configuration and distinct speaker settings. Route generated PCM through positional playback, animate the sensor or mouth and retain subtitles. Test asking for directions, accepting guidance while walking and interrupting mid-reply.

## Deployment choices

Keep authored interactions available offline. Compare optional cloud text generation, a Mac-hosted model on the local network and a quantized model on the Nord 4. OpenRouter and OpenAI are selectable. Keep credentials out of the APK. Disclose remote text processing before enabling it. Keep raw audio transient by default and allow clearing retained character memories.

Measure recognition errors, end-of-turn to first audible reply, frame pacing, memory, heat and battery with the scene running. Test network loss and permission denial. Consider a shared package for Hanyu-Xue, Super Chat and Periapsis after a second consumer works. Mandarin-speaking station residents remain an optional later experiment.

## Character voices and reactions — Gemini handoff, 29 December 2026

**Deepak chose original Pip A after comparing it with A+C.** Keep A's light voice and subtle electronic treatment. Leave automatic chirps out of dialogue. The original take has an opening chirp, so [Pip A speech only](../../art/voices/Pip-A-speech.wav) removes the first 8,500 samples (including the opening pause) without resynthesizing the speech. [Original A](../../art/voices/auditions/A.wav) remains the listening reference. The standalone robot reactions are separate experiments. Deepak has not selected them for gameplay.

### Audition record

All five takes use “Ah! There you are! I've been looking for you. Um… could you come and look at this?” The [audition scripts and WAVs](../../art/voices/auditions/) preserve the exact recipes. The two numbers in the blend are percentages of Kokoro voice arrays. Pitch is the sample stepping factor and also changes duration.

| Take | Blend | Pitch / speed | Modulation depth / frequency | Direction |
|---|---|---|---|---|
| A | af_sky 75 + am_puck 25 | 1.17 / 0.96 | 0.12 / 83 Hz | Bright, curious, selected |
| B | bm_george 58 + bm_fable 42 | 1.13 / 0.94 | 0.09 / 64 Hz | Gentle British |
| C | am_puck 77 + af_bella 23 | 1.26 / 0.91 | 0.38 / 99 Hz | Strong robot effects and chirps |
| D | af_heart 65 + af_nicole 35 | 1.035 / 0.95 | 0.06 / 54 Hz | Soft and affectionate |
| Pip-AC | A blend | 1.17 / 0.96 | 0.38 / 99 Hz | C effects and chirps, passed over |

The Mac setup uses `tools/setup-voices.sh`. To reproduce the experiments, copy the two scripts into a scratch directory and run them from the repository root with `Builds/voices/env/bin/python`. They write beside themselves. Local original outputs, comparison reels and the two old ZIPs remain in ignored `Builds/Pip-auditions/`. The ZIPs contain the rejected hybrid. Use the individual files under `art/voices/` for development.

### Pip dialogue (T25k)

Start in `tools/voice_worker.py` and `game/station_audio.gd`. Add a stable Pip A preset to the picker in `game/api_settings.gd`. Use it for Pip on fresh supported installs, preserve explicit user settings in `user://station-voices.cfg` and keep Anya independent. The current Mac defaults are George and Heart. Keep the system voice fallback available.

Use English US and mix the two voice arrays before synthesis. Follow `audition.py` for 24 kHz mono processing, including the short delays, soft saturation and peak limit. Its three sentence speed multipliers are 1.035, 1 and 0.97, with pitch multipliers 1.025, 1 and 0.99. These are performance choices for this line. Start with the base values for arbitrary text. Skip the chirp generator. Compare the reference line and a new reply, check interruption and stale replies (T25d), then verify settings across restart and unavailable model fallback (T25c/T25j).

### Reactions (T25l)

The [nine standalone cues](../../art/voices/reactions/) are 16-bit mono WAVs. Each actor has separate `-hit`, `-float` and `-fall` files. Player and Anya use 48 kHz, Pip uses 24 kHz. Sound generated the human effects as dry nonverbal performances. The first takes supplied impact grunts. Separate takes supplied floating breaths. Landing grunts were slowed to 0.83 speed. The male player casting is provisional and Anya's voice match is unverified. Pip's three electronic reactions were synthesized in `hybrid.py`. The edited reels and hybrid were auditioned. Gameplay mixing remains untested.

For the first pass try human cues on damage, release into free flight and hard landing. Trigger once per event, use impact speed relative to the floor for landing intensity, suppress repeated hits within a short interval and avoid chatter on ordinary steps. Keep dialogue intelligible. Coordinate resident positioning with T25h. Check mute, pause, respawn, gravity changes and repeated damage. Preview Pip's cues separately before enabling them. Later experiments could vary breathing with exertion, motor load with gravity and vocal delivery with stress.

The Android build stages `game/audio`. Copy only chosen gameplay sounds into that tree and verify the exported package. Keep the audition material outside the game.

### Offline Android synthesis (T25m, alongside T25b and T25i)

The Mac Python worker already uses ONNX Runtime. The Android Java bridge in `native/StationVoice.java` handles recognition. Speech output currently uses system TTS. `build-android.sh` adds Java bytecode to a template APK, with Gradle disabled and ARM64 enabled in the export preset. A native speech library also needs its ARM64 shared libraries, dependencies, pronunciation data and model files packaged or installed separately.

1. Revisit T25a's Hanyu-Xue implementation and the [sherpa-onnx Android Kokoro examples](https://k2-fsa.github.io/sherpa/onnx/tts/apk.html). Try an isolated offline utterance before changing the export workflow. Check compatibility of the model, English phonemes, tokenizer and preblended voice table against A. A matching speaker name alone cannot establish a voice match.
2. If custom blends are impractical there, evaluate [ONNX Runtime Java](https://onnxruntime.ai/docs/get-started/with-java.html) with equivalent English text processing. Run synthesis off the game thread, reuse a session, return PCM with a request ID and discard stale audio. Keep system speech during initialization or failure.
3. The local quantized model is about 88 MiB and all 54 voices about 27 MiB. Each uncompressed voice array is 522,240 bytes. The earlier 99–123 MB incremental estimate assumes trimmed voices and 10–30 MB for libraries. Measure the actual package, offline cold and warm start, time to first audible sample, peak memory, frame pacing, heat and battery on the Nord 4. No Android neural benchmark or integration was performed.

**Signed off by Astra 6.3 — 29 December 2026.** Scope covers voice auditions, reaction assets, source inspection and integration planning. Gemini owns the next implementation pass at Deepak's request.
