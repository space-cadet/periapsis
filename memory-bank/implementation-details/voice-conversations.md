# Spoken station conversations

## Reuse assessment

Hanyu-Xue's T24 Android engine lives in sibling checkout `hanyu-xue/lib/local-speech`. Its README and `android/src/main/java/com/qog/localspeech/SpeechEngine.kt` describe the Kotlin library, Sherpa-ONNX dependency, model installation, PCM capture, partial transcripts, refinement and synthesis. It runs independently of Expo. Models are app-private. Plan separate installation and storage for Asterion.

Hanyu-Xue T25 uses local Mandarin recognition, Android speech playback and a remote language model. Its phone trial is encouraging. English recognition, voices, concurrent rendering and the Godot binding remain untested. Consult `artifacts/chinese-learn/lib/voice/conversation.ts`, the conversation screen and `lib/chat/src/providers.ts` for turn handling and provider selection. Port the behaviour to the game. The TypeScript tutor and its review format are specific to the learning app.

## Proposed first exchange

1. Approach the atrium robot and tap Talk. Request microphone access on demand. Offer authored choices if declined. Use a Godot Android plugin and Gradle integration to run capture and inference off the game thread.
2. Show partial English text. Support automatic turn completion and manual Done. Confirm uncertain transcripts. Stop playback before listening, cancel obsolete replies on interruption, pause or departure, and release the microphone.
3. Supply the selected provider with the actor's role, known places, relevant history, nearby observations and permitted actions. A possible reply is `{"speech":"Shall I show you?","emotion":"helpful","action":"guide_player","destination":"gallery","gesture":"point"}`. Validate through [game rules](interactions.md) before announcing success.
4. Try an English system voice first. Evaluate Kokoro with English configuration and distinct speaker settings. Route generated PCM through positional playback, animate the sensor or mouth and retain subtitles. Test asking for directions, accepting guidance while walking and interrupting mid-reply.

## Deployment choices

Keep authored interactions available offline. Compare optional cloud text generation, a Mac-hosted model on the local network and a quantized model on the Nord 4. No provider has been selected. Keep credentials out of the APK. Disclose remote text processing before enabling it. Keep raw audio transient by default and allow clearing retained character memories.

Measure recognition errors, end-of-turn to first audible reply, frame pacing, memory, heat and battery with the scene running. Test network loss and permission denial. Consider a shared package for Hanyu-Xue, Super Chat and Periapsis after a second consumer works. Mandarin-speaking station residents remain an optional later experiment.
