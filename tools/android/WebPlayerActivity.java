package com.blackengine.player;

import android.app.Activity;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.util.Log;
import android.view.View;
import android.view.WindowManager;
import android.webkit.ConsoleMessage;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.Locale;
import java.util.Map;

/** Offline Android shell for the exact BlackEngine Web gameplay package. */
public final class WebPlayerActivity extends Activity {
    private static final String TAG="BlackEngine";
    private static final String ORIGIN="https://appassets.androidplatform.net";
    private static final String START_URL=ORIGIN+"/site/index.html";
    private static final String PREFIX="/site/";
    private WebView webView;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().setStatusBarColor(Color.rgb(9,14,24));
        getWindow().setNavigationBarColor(Color.rgb(9,14,24));
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        webView=new WebView(this);
        webView.setBackgroundColor(Color.rgb(9,14,24));
        webView.setOverScrollMode(View.OVER_SCROLL_NEVER);
        WebSettings settings=webView.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setDatabaseEnabled(false);
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(false);
        settings.setSupportZoom(false);
        settings.setBuiltInZoomControls(false);
        settings.setDisplayZoomControls(false);
        settings.setTextZoom(100);
        settings.setLoadWithOverviewMode(false);
        settings.setUseWideViewPort(true);
        settings.setMediaPlaybackRequiresUserGesture(true);
        settings.setCacheMode(WebSettings.LOAD_NO_CACHE);
        if ((getApplicationInfo().flags & android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE)!=0)
            WebView.setWebContentsDebuggingEnabled(true);
        webView.setWebViewClient(new LocalAssets());
        webView.setWebChromeClient(new WebChromeClient() {
            @Override public boolean onConsoleMessage(ConsoleMessage message) {
                Log.i(TAG,"Web " + message.message() + " @" + message.lineNumber());
                return true;
            }
        });
        setContentView(webView);
        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_FULLSCREEN |
                View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);
        webView.loadUrl(START_URL);
        Log.i(TAG,"Offline WebView player starting");
    }

    @Override public void onBackPressed() {
        if (WebPlayerConfig.PLAYER_POSITION_HUD && webView!=null) {
            webView.evaluateJavascript("(()=>{const f=window.blackEnginePauseFromAndroid;return typeof f===\"function\"?(f()?\"paused\":\"running\"):\"not-ready\"})()",
                    value -> Log.i(TAG,"Android Back control "+value));
            return;
        }
        super.onBackPressed();
    }

    @Override protected void onResume() {
        super.onResume();
        if (webView!=null) webView.onResume();
    }

    @Override protected void onPause() {
        if (webView!=null) webView.onPause();
        super.onPause();
    }

    @Override protected void onDestroy() {
        if (webView!=null) {
            webView.loadUrl("about:blank");
            webView.stopLoading();
            webView.destroy();
            webView=null;
        }
        super.onDestroy();
    }

    private final class LocalAssets extends WebViewClient {
        @Override public WebResourceResponse shouldInterceptRequest(WebView view,WebResourceRequest request) {
            Uri uri=request.getUrl();
            if (uri==null || !"https".equals(uri.getScheme()) || !"appassets.androidplatform.net".equals(uri.getHost()))
                return missing();
            String path=uri.getPath();
            if (path==null || !path.startsWith(PREFIX) || path.contains("..") || path.contains("\\")) return missing();
            String asset=path.substring(1);
            try {
                InputStream stream=getAssets().open(asset);
                Map<String,String> headers=new HashMap<>();
                headers.put("Cache-Control","no-store");
                headers.put("Access-Control-Allow-Origin","*");
                headers.put("X-Content-Type-Options","nosniff");
                String mime=mime(asset);
                return new WebResourceResponse(mime,isText(mime)?"UTF-8":null,200,"OK",headers,stream);
            } catch (IOException error) {
                Log.w(TAG,"APK asset missing: "+asset,error);
                return missing();
            }
        }

        @Override public boolean shouldOverrideUrlLoading(WebView view,WebResourceRequest request) {
            Uri uri=request.getUrl();
            return uri==null || !ORIGIN.equals(uri.getScheme()+"://"+uri.getHost()) ||
                    uri.getPath()==null || !uri.getPath().startsWith(PREFIX);
        }

        @Override public void onPageFinished(WebView view,String url) {
            Log.i(TAG,"Offline WebView page ready");
        }
    }

    private static boolean isText(String mime) {
        return mime.startsWith("text/") || mime.equals("application/javascript") ||
                mime.equals("application/json") || mime.equals("image/svg+xml");
    }

    private static String mime(String path) {
        String lower=path.toLowerCase(Locale.ROOT);
        if (lower.endsWith(".html") || lower.endsWith(".htm")) return "text/html";
        if (lower.endsWith(".js") || lower.endsWith(".mjs")) return "application/javascript";
        if (lower.endsWith(".css")) return "text/css";
        if (lower.endsWith(".wasm")) return "application/wasm";
        if (lower.endsWith(".json")) return "application/json";
        if (lower.endsWith(".svg")) return "image/svg+xml";
        if (lower.endsWith(".png")) return "image/png";
        if (lower.endsWith(".webp")) return "image/webp";
        if (lower.endsWith(".gif")) return "image/gif";
        if (lower.endsWith(".mp4")) return "video/mp4";
        if (lower.endsWith(".ico")) return "image/x-icon";
        if (lower.endsWith(".txt")) return "text/plain";
        return "application/octet-stream";
    }

    private static WebResourceResponse missing() {
        Map<String,String> headers=new HashMap<>();
        headers.put("Cache-Control","no-store");
        return new WebResourceResponse("text/plain","UTF-8",404,"Not Found",headers,
                new ByteArrayInputStream("not found".getBytes(StandardCharsets.UTF_8)));
    }
}
