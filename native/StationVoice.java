package org.periapsis.asterion;

import android.app.Activity;
import android.content.Intent;
import android.os.Build;
import android.os.Bundle;
import android.speech.*;
import java.util.ArrayList;
import java.util.Locale;
import java.util.concurrent.atomic.AtomicReference;

// Godot polls the latest update. SpeechRecognizer must run on the UI thread.
public final class StationVoice implements RecognitionListener {
    private static final AtomicReference<String> update = new AtomicReference<>("");
    private static StationVoice current;
    private SpeechRecognizer recognizer;
    private Intent request;
    private boolean started;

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
                Locale locale = Locale.getDefault();
                String language = "en".equals(locale.getLanguage()) ? locale.toLanguageTag() : "en-US";
                Intent intent = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE, language)
                    .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                    .putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true);
                next.request = intent;
                if (Build.VERSION.SDK_INT >= 33) next.selectEnglish(activity);
                else next.listen(language);
            } catch (RuntimeException error) {
                if (current != null) current.close();
                update.set("error Check microphone access and offline English speech data.");
            }
        });
    }

    private void selectEnglish(Activity activity) {
        String preferred = request.getStringExtra(RecognizerIntent.EXTRA_LANGUAGE);
        recognizer.checkRecognitionSupport(request, activity.getMainExecutor(), new RecognitionSupportCallback() {
            public void onSupportResult(RecognitionSupport support) {
                String selected = null;
                for (String tag : support.getInstalledOnDeviceLanguages()) {
                    if (!"en".equals(Locale.forLanguageTag(tag).getLanguage())) continue;
                    if (selected == null || tag.equalsIgnoreCase("en-US")) selected = tag;
                    if (tag.equalsIgnoreCase(preferred)) {
                        selected = tag;
                        break;
                    }
                }
                listen(selected == null ? preferred : selected);
            }
            public void onError(int reason) { listen(preferred); }
        });
        // Some services never answer the support query.
        activity.getWindow().getDecorView().postDelayed(() -> listen(preferred), 1200);
    }

    private void listen(String language) {
        if (current != this || started) return;
        started = true;
        request.putExtra(RecognizerIntent.EXTRA_LANGUAGE, language);
        try {
            recognizer.startListening(request);
        } catch (RuntimeException error) {
            publish("error Could not start offline speech recognition.");
            close();
        }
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
        if (reason == SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE ||
                reason == SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED) {
            String tag = request.getStringExtra(RecognizerIntent.EXTRA_LANGUAGE);
            String message = "Install offline English speech data in Android settings and try again.";
            if (Build.VERSION.SDK_INT >= 33 && reason == SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE) {
                try {
                    recognizer.triggerModelDownload(request);
                    message = "Requested offline speech data (" + tag + "). Try Speak again after download.";
                } catch (RuntimeException ignored) {
                    // The service may require manual installation.
                }
            }
            publish("error " + message);
            close();
            return;
        }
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
