package org.periapsis.boarding;

import android.app.Activity;
import android.os.Bundle;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.webkit.WebResourceRequest;

public class Boarding extends Activity {
    private WebView game;

    public void onCreate(Bundle state) {
        super.onCreate(state);
        game = new WebView(this);
        game.getSettings().setJavaScriptEnabled(true);
        game.getSettings().setAllowFileAccess(false);
        game.getSettings().setAllowContentAccess(false);
        game.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                return true;
            }
        });
        setContentView(game);
        game.loadUrl("file:///android_asset/index.html");
    }

    public void onPause() {
        game.evaluateJavascript("if(typeof playing !== 'undefined' && playing) pause()", null);
        game.onPause();
        super.onPause();
    }

    public void onResume() {
        super.onResume();
        game.onResume();
    }
}
