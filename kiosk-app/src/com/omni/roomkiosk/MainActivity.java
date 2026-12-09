package com.omni.roomkiosk;

import android.app.Activity;
import android.app.ActivityManager;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.view.Gravity;
import android.widget.FrameLayout;
import android.widget.TextView;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.webkit.CookieManager;
import android.webkit.WebResourceError;
import android.webkit.WebBackForwardList;
import android.webkit.WebHistoryItem;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

public class MainActivity extends Activity implements Agent.Ui {
    /** Return to the start page after this long with no touches. */
    static final long IDLE_RESET_MS = 3 * 60 * 1000;
    static final long RETRY_MS = 10 * 1000;

    private WebView web;
    private TextView pullIndicator;
    private StatusOverlay status;
    private float pullStartY = -1;
    private boolean refreshing = false;
    /** Set after an error or idle reset; history is wiped once the real page loads. */
    private boolean clearHistoryOnLoad = false;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable idleReset = () -> {
        if (web != null && !Config.startUrl(this).equals(web.getUrl())) goHome();
    };
    private final Runnable retry = this::goHome;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);

        web = new WebView(this);
        web.setBackgroundColor(Color.parseColor("#1b2a3a"));
        FrameLayout root = new FrameLayout(this);
        root.addView(web, new FrameLayout.LayoutParams(-1, -1));
        pullIndicator = buildPullIndicator();
        root.addView(pullIndicator);
        status = new StatusOverlay(this, root);
        status.start();
        setContentView(root);

        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setDatabaseEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setSupportMultipleWindows(false);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        CookieManager.getInstance().setAcceptCookie(true);
        CookieManager.getInstance().setAcceptThirdPartyCookies(web, true);

        web.setWebViewClient(new WebViewClient() {
            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest req) {
                String scheme = req.getUrl().getScheme();
                // Stay inside the WebView; never hand off to other apps (tel:, sms:, intent:, ...)
                return !("https".equals(scheme) || "http".equals(scheme));
            }

            @Override
            public void onPageFinished(WebView view, String url) {
                if (refreshing) endRefresh();
                if (clearHistoryOnLoad && isWeb(url)) {
                    view.clearHistory();
                    clearHistoryOnLoad = false;
                }
            }

            @Override
            public void onReceivedError(WebView view, WebResourceRequest req, WebResourceError err) {
                if (req.isForMainFrame()) {
                    clearHistoryOnLoad = true;
                    view.loadDataWithBaseURL(null, offlinePage(), "text/html", "utf-8", null);
                    handler.removeCallbacks(retry);
                    handler.postDelayed(retry, RETRY_MS);
                }
            }
        });

        if (savedInstanceState != null) web.restoreState(savedInstanceState);
        else goHome();
        scheduleIdleReset();

        Agent agent = Agent.get(this);
        agent.attach(this);
        agent.start();
    }

    // ---- remote commands (Agent.Ui), always called on the main thread ----

    @Override
    public void reloadFresh() {
        if (web == null) return;
        web.getSettings().setCacheMode(WebSettings.LOAD_NO_CACHE);
        if (isWeb(web.getUrl())) web.reload(); else goHome();
        handler.postDelayed(() -> { if (web != null) web.getSettings().setCacheMode(WebSettings.LOAD_DEFAULT); }, 15_000);
    }

    @Override
    public void clearCacheAndReload() {
        if (web == null) return;
        web.clearCache(true);
        goHome();
    }

    @Override
    public void loadStartUrl() {
        goHome();
    }

    @Override
    public String currentUrl() {
        return web == null ? null : web.getUrl();
    }

    @Override
    public void screenshot(java.util.function.Consumer<String> done) {
        View root = getWindow().getDecorView();
        int w = root.getWidth(), h = root.getHeight();
        if (w <= 0 || h <= 0) { done.accept(null); return; }
        android.graphics.Bitmap full = android.graphics.Bitmap.createBitmap(w, h, android.graphics.Bitmap.Config.ARGB_8888);
        android.view.PixelCopy.request(getWindow(), full, result -> {
            if (result != android.view.PixelCopy.SUCCESS) { done.accept(null); return; }
            int tw = Math.min(800, w);
            android.graphics.Bitmap small = android.graphics.Bitmap.createScaledBitmap(full, tw, Math.round(h * (tw / (float) w)), true);
            java.io.ByteArrayOutputStream out = new java.io.ByteArrayOutputStream();
            small.compress(android.graphics.Bitmap.CompressFormat.JPEG, 72, out);
            done.accept(android.util.Base64.encodeToString(out.toByteArray(), android.util.Base64.NO_WRAP));
        }, handler);
    }

    @Override
    protected void onResume() {
        super.onResume();
        hideSystemBars();
        if (Kiosk.isOwner(this)) {
            ActivityManager am = getSystemService(ActivityManager.class);
            if (am.getLockTaskModeState() == ActivityManager.LOCK_TASK_MODE_NONE) {
                try { Kiosk.lockDown(this); } catch (Exception e) { Log.e(Kiosk.TAG, "lockDown", e); }
                try { startLockTask(); } catch (Exception e) { Log.e(Kiosk.TAG, "startLockTask", e); }
            }
        }
        if (web != null) web.onResume();
    }

    @Override
    protected void onPause() {
        if (web != null) web.onPause();
        super.onPause();
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) hideSystemBars();
    }

    @Override
    public boolean dispatchTouchEvent(MotionEvent ev) {
        scheduleIdleReset();
        trackPullToRefresh(ev);
        return super.dispatchTouchEvent(ev);
    }

    @Override
    public void onBackPressed() {
        if (web == null) return;
        WebBackForwardList list = web.copyBackForwardList();
        int i = list.getCurrentIndex();
        WebHistoryItem prev = i > 0 ? list.getItemAtIndex(i - 1) : null;
        if (prev != null && isWeb(prev.getUrl())) {
            web.goBack();
        } else if (!isWeb(web.getUrl())) {
            goHome(); // blank or offline page: recover instead of staying stuck
        }
        // otherwise swallow: there is nowhere to go back to
    }

    @Override
    protected void onSaveInstanceState(Bundle out) {
        super.onSaveInstanceState(out);
        if (web != null) web.saveState(out);
    }

    @Override
    protected void onDestroy() {
        handler.removeCallbacksAndMessages(null);
        if (status != null) status.stop();
        Agent.get(this).detach(this);
        if (web != null) { web.destroy(); web = null; }
        super.onDestroy();
    }

    // ---- pull down from the top of the page to reload it ----

    private int dp(float v) {
        return Math.round(v * getResources().getDisplayMetrics().density);
    }

    private TextView buildPullIndicator() {
        TextView t = new TextView(this);
        t.setText("\u21BB");
        t.setTextSize(22);
        t.setTextColor(Color.parseColor("#1b2a3a"));
        t.setGravity(Gravity.CENTER);
        GradientDrawable bg = new GradientDrawable();
        bg.setShape(GradientDrawable.OVAL);
        bg.setColor(Color.WHITE);
        t.setBackground(bg);
        t.setElevation(dp(6));
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(dp(44), dp(44));
        lp.gravity = Gravity.TOP | Gravity.CENTER_HORIZONTAL;
        t.setLayoutParams(lp);
        t.setTranslationY(-dp(60));
        t.setAlpha(0f);
        return t;
    }

    private void trackPullToRefresh(MotionEvent ev) {
        if (web == null || refreshing) return;
        float threshold = dp(110);
        switch (ev.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                // only arm when the page is scrolled all the way to the top
                pullStartY = web.canScrollVertically(-1) ? -1 : ev.getRawY();
                break;
            case MotionEvent.ACTION_MOVE: {
                if (pullStartY < 0) return;
                float dy = ev.getRawY() - pullStartY;
                if (dy <= 0) { resetIndicator(); return; }
                float progress = Math.min(dy / threshold, 1f);
                pullIndicator.setTranslationY(-dp(60) + Math.min(dy * 0.5f, dp(90)));
                pullIndicator.setAlpha(progress);
                pullIndicator.setRotation(progress * 270f);
                break;
            }
            case MotionEvent.ACTION_UP: {
                if (pullStartY < 0) return;
                float dy = ev.getRawY() - pullStartY;
                pullStartY = -1;
                if (dy >= threshold) startRefresh(); else resetIndicator();
                break;
            }
            case MotionEvent.ACTION_CANCEL:
            case MotionEvent.ACTION_POINTER_DOWN:
                pullStartY = -1;
                resetIndicator();
                break;
        }
    }

    private void startRefresh() {
        Log.i(Kiosk.TAG, "pull-to-refresh: reloading " + web.getUrl());
        refreshing = true;
        pullIndicator.animate().translationY(dp(24)).alpha(1f).setDuration(150).start();
        pullIndicator.animate().rotationBy(3600f).setDuration(10_000).start();
        // bypass the HTTP cache so a fresh deploy shows up
        web.getSettings().setCacheMode(WebSettings.LOAD_NO_CACHE);
        if (isWeb(web.getUrl())) web.reload(); else goHome();
        handler.postDelayed(this::endRefresh, 15_000); // safety net
    }

    private void endRefresh() {
        if (!refreshing) return;
        refreshing = false;
        web.getSettings().setCacheMode(WebSettings.LOAD_DEFAULT);
        resetIndicator();
    }

    private void resetIndicator() {
        pullIndicator.animate().cancel();
        pullIndicator.animate().translationY(-dp(60)).alpha(0f).rotation(0f).setDuration(200).start();
    }

    private void goHome() {
        if (web == null) return;
        clearHistoryOnLoad = true;
        web.loadUrl(Config.startUrl(this));
    }

    private static boolean isWeb(String url) {
        return url != null && (url.startsWith("https://") || url.startsWith("http://"));
    }

    private void scheduleIdleReset() {
        handler.removeCallbacks(idleReset);
        handler.postDelayed(idleReset, IDLE_RESET_MS);
    }

    private void hideSystemBars() {
        WindowInsetsController c = getWindow().getInsetsController();
        if (c != null) {
            c.hide(WindowInsets.Type.systemBars());
            c.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
        }
    }

    private static String offlinePage() {
        return "<html><body style='margin:0;height:100vh;display:flex;align-items:center;"
            + "justify-content:center;background:#1b2a3a;color:#fff;font-family:sans-serif;"
            + "text-align:center'><div><h2>Connecting&hellip;</h2>"
            + "<p style='opacity:.7'>Waiting for the network. This page retries automatically.</p>"
            + "</div></body></html>";
    }
}
