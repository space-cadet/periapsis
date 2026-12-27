package org.periapsis.asterion;

import android.app.Activity;
import android.content.Intent;
import android.os.Build;
import android.os.Bundle;
import android.speech.*;
import java.util.ArrayList;
import java.util.concurrent.atomic.AtomicReference;

// Godot polls the latest update. SpeechRecognizer must run on the UI thread.
public final class StationVoice implements RecognitionListener {
    private static final AtomicReference<String> update = new AtomicReference<>("");
    private static StationVoice current;
    private SpeechRecognizer recognizer;

    public static String poll() { return update.getAndSet(""); }

    public static void command(Activity activity, String action) {
        activity.runOnUiThread(() -> {
            if ("done".equals(action)) {
                if (current != null) current.recognizer.stopListening();
                return;
            }
            if (current != null) current.close();
            update.set("");
            if (!"start".equals(action)) return;
            try {
                if (Build.VERSION.SDK_INT < 31 || !SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)) {
                    update.set("error On-device recognition unavailable. Check English speech data.");
                    return;
                }
                StationVoice next = new StationVoice();
                next.recognizer = SpeechRecognizer.createOnDeviceSpeechRecognizer(activity);
                current = next;
                next.recognizer.setRecognitionListener(next);
                Intent intent = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE, "en-US")
                    .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                    .putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true);
                next.recognizer.startListening(intent);
            } catch (RuntimeException error) {
                if (current != null) current.close();
                update.set("error Check microphone access and offline English speech data.");
            }
        });
    }

    private void close() {
        current = null;
        recognizer.cancel();
        recognizer.destroy();
    }
    private void publish(String text) { if (current == this) update.set(text); }
    private String top(Bundle results) {
        ArrayList<String> words = results.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
        return words == null || words.isEmpty() ? "" : words.get(0);
    }
    public void onResults(Bundle b) {
        if (current != this) return;
        String words = top(b);
        publish(words.isEmpty() ? "error Please try again." : "final " + words);
        close();
    }
    public void onError(int reason) {
        if (current != this) return;
        publish("error Speech unavailable (" + reason + "). Check microphone and English speech data.");
        close();
    }
    public void onPartialResults(Bundle b) { publish("partial " + top(b)); }
    public void onReadyForSpeech(Bundle b) { publish("ready"); }
    public void onBeginningOfSpeech() {}
    public void onEndOfSpeech() {}
    public void onRmsChanged(float rms) {}
    public void onBufferReceived(byte[] data) {}
    public void onEvent(int type, Bundle b) {}
}
