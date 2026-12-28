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
