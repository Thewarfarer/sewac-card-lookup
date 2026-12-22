package org.ecoparadigm.cardcheck;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Color;
import android.nfc.NfcAdapter;
import android.nfc.Tag;
import android.os.Bundle;
import android.provider.Settings;
import android.webkit.JavascriptInterface;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

/**
 * Shows the card-check page and feeds it card UIDs read with the phone's
 * own NFC, since Web NFC only exists in Chrome.
 *
 * The page sees window.SewacNative and gets each card via
 * window.onNativeUid("04A31F22"), the same format the enrollment unit stores.
 */
public class MainActivity extends Activity {

    private WebView web;
    private NfcAdapter nfc;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().setStatusBarColor(Color.parseColor("#0f766e"));

        web = new WebView(this);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        web.addJavascriptInterface(new Bridge(), "SewacNative");
        web.setWebViewClient(new WebViewClient() {
            @Override
            public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
                // Keep the page in the app; anything else opens in the browser.
                if (r.getUrl().getHost() != null
                        && r.getUrl().getHost().endsWith("github.io")) return false;
                startActivity(new Intent(Intent.ACTION_VIEW, r.getUrl()));
                return true;
            }
        });
        setContentView(web);

        nfc = NfcAdapter.getDefaultAdapter(this);
        if (state == null) web.loadUrl(getString(R.string.start_url));
        else web.restoreState(state);
    }

    @Override
    protected void onSaveInstanceState(Bundle out) {
        super.onSaveInstanceState(out);
        web.saveState(out);
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (nfc != null && nfc.isEnabled()) {
            // Reader mode: tags come straight here instead of the system
            // "new tag" screen, and works for MIFARE Classic UIDs too.
            nfc.enableReaderMode(this, this::onTag,
                    NfcAdapter.FLAG_READER_NFC_A | NfcAdapter.FLAG_READER_NFC_B
                    | NfcAdapter.FLAG_READER_NFC_F | NfcAdapter.FLAG_READER_NFC_V
                    | NfcAdapter.FLAG_READER_SKIP_NDEF_CHECK, null);
        }
        // Let the page refresh its "NFC is off" notice after visiting settings.
        web.evaluateJavascript("window.onNativeResume && onNativeResume()", null);
    }

    @Override
    protected void onPause() {
        super.onPause();
        if (nfc != null) nfc.disableReaderMode(this);
    }

    private void onTag(Tag tag) {
        StringBuilder hex = new StringBuilder();
        for (byte b : tag.getId()) hex.append(String.format("%02X", b));
        String uid = hex.toString();
        runOnUiThread(() -> web.evaluateJavascript(
                "window.onNativeUid && onNativeUid('" + uid + "')", null));
    }

    @Override
    public void onBackPressed() {
        if (web.canGoBack()) web.goBack();
        else super.onBackPressed();
    }

    class Bridge {
        /** "on", "off" or "none" (no NFC hardware). */
        @JavascriptInterface
        public String nfcState() {
            if (nfc == null) return "none";
            return nfc.isEnabled() ? "on" : "off";
        }

        @JavascriptInterface
        public void openNfcSettings() {
            runOnUiThread(() -> startActivity(new Intent(Settings.ACTION_NFC_SETTINGS)));
        }
    }
}
