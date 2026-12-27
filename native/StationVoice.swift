import Foundation
import AVFoundation
import Speech

// One process per utterance. Only status and text cross the pipe into Godot.
func emit(_ kind: String, _ text: String = "") {
    print(kind + " " + text.replacingOccurrences(of: "\n", with: " "))
    fflush(stdout)
}
func fail(_ reason: String) -> Never {
    emit("error", reason)
    exit(1)
}

final class Listener {
    let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    let engine = AVAudioEngine()
    let request = SFSpeechAudioBufferRecognitionRequest()
    var task: SFSpeechRecognitionTask?
    var quiet: DispatchWorkItem?
    var last = ""
    var ended = false

    func start() {
        guard let recognizer, recognizer.supportsOnDeviceRecognition else {
            fail("Enable English (US) dictation on this Mac and install its speech data.")
        }
        guard recognizer.isAvailable else { fail("Speech recognition is unavailable.") }
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.contextualStrings = ["Pip", "Anya", "skitter", "atrium", "observation gallery"]
        let mic = engine.inputNode
        let format = mic.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { fail("No microphone available.") }
        mic.installTap(onBus: 0, bufferSize: 1024, format: format) { [request] buffer, _ in
            request.append(buffer)
        }
        task = recognizer.recognitionTask(with: request) { result, error in
            DispatchQueue.main.async {
                if let result {
                    self.last = result.bestTranscription.formattedString
                    if result.isFinal { self.finish() }
                    emit("partial", self.last)
                    self.quiet?.cancel()
                    let stop = DispatchWorkItem { self.done() }
                    self.quiet = stop
                    DispatchQueue.main.asyncAfter(deadline: .now()+1.35, execute: stop)
                } else if error != nil { fail("No clear speech. Try again or check English dictation.") }
            }
        }
        do { try engine.start() } catch { fail("Could not start the microphone.") }
        emit("ready")
        DispatchQueue.main.asyncAfter(deadline: .now()+15) { self.done() }
    }

    func done() {
        guard !ended else { return }
        ended = true
        engine.stop()
        request.endAudio()
        DispatchQueue.main.asyncAfter(deadline: .now()+1.5) { self.finish() }
    }

    func finish() -> Never {
        engine.stop()
        if last.isEmpty { fail("No speech detected. Try again.") }
        emit("final", last)
        exit(0)
    }
}
let listener = Listener()
if CommandLine.arguments.contains("--check") {
    print("On-device English supported:", listener.recognizer?.supportsOnDeviceRecognition == true)
    exit(0)
}
let parent = getppid()
let monitor = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
    if getppid() != parent { exit(0) }
}
DispatchQueue.global().async {
    if readLine() == "done" { DispatchQueue.main.async { listener.done() } }
}
AVCaptureDevice.requestAccess(for: .audio) { granted in
    guard granted else { fail("Allow microphone access in System Settings.") }
    SFSpeechRecognizer.requestAuthorization { status in
        guard status == .authorized else { fail("Allow Speech Recognition in System Settings.") }
        DispatchQueue.main.async { listener.start() }
    }
}
RunLoop.main.run()
