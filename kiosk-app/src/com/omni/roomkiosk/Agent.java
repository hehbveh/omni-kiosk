package com.omni.roomkiosk;

import android.app.ActivityManager;
import android.app.PendingIntent;
import android.app.admin.DevicePolicyManager;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageInfo;
import android.content.pm.PackageInstaller;
import android.net.ConnectivityManager;
import android.net.LinkAddress;
import android.net.LinkProperties;
import android.net.NetworkCapabilities;
import android.net.wifi.WifiConfiguration;
import android.net.wifi.WifiInfo;
import android.net.wifi.WifiManager;
import android.os.BatteryManager;
import android.os.Build;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.PowerManager;
import android.os.SystemClock;
import android.provider.Settings;
import android.util.Log;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;

/**
 * Checks in with the control server every few seconds: sends status, receives commands,
 * runs them (only the fixed set below) and reports the result. There is deliberately no
 * "run any shell command".
 */
final class Agent {
    /** What the agent needs from the on-screen activity. All calls arrive on the main thread. */
    interface Ui {
        void reloadFresh();
        void clearCacheAndReload();
        void loadStartUrl();
        String currentUrl();
        /** Calls back with a base64 JPEG, or null on failure. */
        void screenshot(java.util.function.Consumer<String> done);
    }

    private static Agent instance;

    static synchronized Agent get(Context c) {
        if (instance == null) instance = new Agent(c.getApplicationContext());
        return instance;
    }

    private final Context ctx;
    private final Handler bg;
    private final Handler main;
    private volatile Ui ui;
    private boolean started = false;
    private long pollMs = 15_000;

    private Agent(Context ctx) {
        this.ctx = ctx;
        HandlerThread t = new HandlerThread("kiosk-agent");
        t.start();
        bg = new Handler(t.getLooper());
        main = new Handler(ctx.getMainLooper());
    }

    void attach(Ui ui) { this.ui = ui; }
    void detach(Ui ui) { if (this.ui == ui) this.ui = null; }

    synchronized void start() {
        if (started) return;
        started = true;
        bg.post(this::loop);
    }

    void pokeNow() {
        bg.removeCallbacks(this::loop);
        bg.post(this::loop);
    }

    private void loop() {
        bg.removeCallbacksAndMessages(null);
        long next = pollMs;
        try {
            if (Config.server(ctx).isEmpty() || Config.token(ctx).isEmpty()) {
                next = 60_000;
            } else {
                checkIn();
            }
        } catch (Exception e) {
            Log.w(Kiosk.TAG, "check-in failed: " + e);
            next = 30_000;
        }
        bg.postDelayed(this::loop, next);
    }

    // ---------------------------------------------------------------- protocol

    private void checkIn() throws Exception {
        JSONObject body = new JSONObject()
                .put("id", deviceId())
                .put("name", deviceName())
                .put("status", status());
        JSONObject resp = post("/api/device/checkin", body);
        pollMs = Math.max(5_000, resp.optLong("poll_ms", 15_000));
        JSONArray cmds = resp.optJSONArray("commands");
        if (cmds == null) return;
        for (int i = 0; i < cmds.length(); i++) {
            JSONObject c = cmds.getJSONObject(i);
            run(c.getInt("id"), c.getString("type"), c.optJSONObject("payload"));
        }
    }

    private void report(int id, boolean ok, String message, String screenshot) {
        try {
            JSONObject b = new JSONObject()
                    .put("device_id", deviceId())
                    .put("command_id", id)
                    .put("ok", ok)
                    .put("message", message == null ? "" : message);
            if (screenshot != null) b.put("screenshot", screenshot);
            post("/api/device/result", b);
        } catch (Exception e) {
            Log.w(Kiosk.TAG, "report failed: " + e);
        }
    }

    private JSONObject post(String path, JSONObject body) throws Exception {
        HttpURLConnection c = (HttpURLConnection) new URL(Config.server(ctx) + path).openConnection();
        try {
            c.setConnectTimeout(10_000);
            c.setReadTimeout(20_000);
            c.setRequestMethod("POST");
            c.setDoOutput(true);
            c.setRequestProperty("content-type", "application/json");
            c.setRequestProperty("x-device-token", Config.token(ctx));
            try (OutputStream os = c.getOutputStream()) {
                os.write(body.toString().getBytes(StandardCharsets.UTF_8));
            }
            int code = c.getResponseCode();
            InputStream is = code < 400 ? c.getInputStream() : c.getErrorStream();
            String text = is == null ? "" : new String(readAll(is), StandardCharsets.UTF_8);
            if (code >= 400) throw new Exception("HTTP " + code + " " + text);
            return text.isEmpty() ? new JSONObject() : new JSONObject(text);
        } finally {
            c.disconnect();
        }
    }

    // ---------------------------------------------------------------- commands

    private void run(int id, String type, JSONObject p) {
        if (p == null) p = new JSONObject();
        Log.i(Kiosk.TAG, "command " + id + " " + type);
        try {
            switch (type) {
                case "ping":
                    report(id, true, "pong", null);
                    break;
                case "reload":
                    onUi(Ui::reloadFresh);
                    report(id, true, "reloaded", null);
                    break;
                case "clear_cache":
                    onUi(Ui::clearCacheAndReload);
                    report(id, true, "cache cleared", null);
                    break;
                case "set_url": {
                    String url = p.getString("url");
                    if (!url.startsWith("https://")) throw new Exception("https only");
                    Config.setStartUrl(ctx, url);
                    onUi(Ui::loadStartUrl);
                    report(id, true, "now showing " + url, null);
                    break;
                }
                case "screenshot": {
                    String img = takeScreenshot();
                    if (img == null) report(id, false, "screen not available", null);
                    else report(id, true, "captured", img);
                    break;
                }
                case "brightness": {
                    int level = Math.max(1, Math.min(255, p.getInt("level")));
                    DevicePolicyManager dpm = ctx.getSystemService(DevicePolicyManager.class);
                    dpm.setSystemSetting(Kiosk.admin(ctx), Settings.System.SCREEN_BRIGHTNESS_MODE, "0");
                    dpm.setSystemSetting(Kiosk.admin(ctx), Settings.System.SCREEN_BRIGHTNESS, String.valueOf(level));
                    report(id, true, "brightness " + level, null);
                    break;
                }
                case "wifi":
                    report(id, true, addWifi(p.getString("ssid"), p.optString("password", "")), null);
                    break;
                case "reboot":
                    report(id, true, "rebooting", null);
                    ctx.getSystemService(DevicePolicyManager.class).reboot(Kiosk.admin(ctx));
                    break;
                case "update":
                    selfUpdate(id, p.getString("url"));
                    break;
                default:
                    report(id, false, "unknown command", null);
            }
        } catch (Exception e) {
            Log.w(Kiosk.TAG, "command " + type + " failed", e);
            report(id, false, String.valueOf(e.getMessage()), null);
        }
    }

    private void onUi(java.util.function.Consumer<Ui> action) throws Exception {
        Ui u = ui;
        if (u == null) throw new Exception("kiosk screen not running");
        main.post(() -> action.accept(u));
    }

    private String takeScreenshot() throws InterruptedException {
        Ui u = ui;
        if (u == null) return null;
        CountDownLatch latch = new CountDownLatch(1);
        AtomicReference<String> out = new AtomicReference<>();
        main.post(() -> u.screenshot(img -> { out.set(img); latch.countDown(); }));
        latch.await(15, TimeUnit.SECONDS);
        return out.get();
    }

    @SuppressWarnings("deprecation")
    private String addWifi(String ssid, String password) throws Exception {
        WifiManager wm = ctx.getSystemService(WifiManager.class);
        if (!wm.isWifiEnabled()) wm.setWifiEnabled(true);
        WifiConfiguration conf = new WifiConfiguration();
        conf.SSID = "\"" + ssid + "\"";
        if (password.isEmpty()) {
            conf.allowedKeyManagement.set(WifiConfiguration.KeyMgmt.NONE);
        } else {
            conf.preSharedKey = "\"" + password + "\"";
        }
        int netId = wm.addNetwork(conf);
        if (netId < 0) throw new Exception("Android rejected the network");
        boolean ok = wm.enableNetwork(netId, true);
        return ok ? "saved and connecting to " + ssid : "saved " + ssid + " (not connected yet)";
    }

    private void selfUpdate(int id, String url) throws Exception {
        if (!url.startsWith("https://")) throw new Exception("https only");
        File apk = new File(ctx.getCacheDir(), "update.apk");
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        c.setConnectTimeout(15_000);
        c.setReadTimeout(60_000);
        try (InputStream in = c.getInputStream(); OutputStream out = new FileOutputStream(apk)) {
            if (c.getResponseCode() != 200) throw new Exception("download HTTP " + c.getResponseCode());
            byte[] buf = new byte[64 * 1024];
            int n;
            while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
        } finally {
            c.disconnect();
        }

        PackageInstaller pi = ctx.getPackageManager().getPackageInstaller();
        PackageInstaller.SessionParams params =
                new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL);
        params.setAppPackageName(ctx.getPackageName());
        if (Build.VERSION.SDK_INT >= 31) {
            params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED);
        }
        int sessionId = pi.createSession(params);
        try (PackageInstaller.Session s = pi.openSession(sessionId)) {
            try (InputStream in = new FileInputStream(apk);
                 OutputStream out = s.openWrite("base.apk", 0, apk.length())) {
                byte[] buf = new byte[64 * 1024];
                int n;
                while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
                s.fsync(out);
            }
            Intent done = new Intent(ctx, InstallReceiver.class);
            PendingIntent pending = PendingIntent.getBroadcast(ctx, sessionId, done,
                    PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_MUTABLE);
            // report first: a successful install kills this process
            report(id, true, "downloaded " + (apk.length() / 1024) + " KB, installing", null);
            s.commit(pending.getIntentSender());
        }
    }

    // ---------------------------------------------------------------- status

    private String deviceId() {
        return Settings.Secure.getString(ctx.getContentResolver(), Settings.Secure.ANDROID_ID);
    }

    private String deviceName() {
        String n = Config.name(ctx);
        return n.isEmpty() ? Build.MODEL + " " + deviceId().substring(0, 4) : n;
    }

    @SuppressWarnings("deprecation")
    private JSONObject status() throws Exception {
        JSONObject s = new JSONObject();

        Intent b = ctx.registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
        if (b != null) {
            int lvl = b.getIntExtra(BatteryManager.EXTRA_LEVEL, -1);
            int scale = b.getIntExtra(BatteryManager.EXTRA_SCALE, 100);
            if (lvl >= 0 && scale > 0) s.put("battery", Math.round(lvl * 100f / scale));
            s.put("plugged", b.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0);
            s.put("temp_c", b.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) / 10.0);
        }

        ConnectivityManager cm = ctx.getSystemService(ConnectivityManager.class);
        NetworkCapabilities caps = cm.getNetworkCapabilities(cm.getActiveNetwork());
        s.put("online", caps != null && caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED));
        LinkProperties lp = cm.getLinkProperties(cm.getActiveNetwork());
        if (lp != null) {
            for (LinkAddress a : lp.getLinkAddresses()) {
                if (a.getAddress().getAddress().length == 4) s.put("ip", a.getAddress().getHostAddress());
            }
        }
        WifiInfo wi = ctx.getSystemService(WifiManager.class).getConnectionInfo();
        if (wi != null && wi.getNetworkId() != -1) s.put("wifi_rssi", wi.getRssi());

        ActivityManager am = ctx.getSystemService(ActivityManager.class);
        ActivityManager.MemoryInfo mi = new ActivityManager.MemoryInfo();
        am.getMemoryInfo(mi);
        s.put("mem_free_mb", mi.availMem / (1024 * 1024));
        s.put("mem_total_mb", mi.totalMem / (1024 * 1024));
        s.put("locked", am.getLockTaskModeState() != ActivityManager.LOCK_TASK_MODE_NONE);

        s.put("uptime_ms", SystemClock.elapsedRealtime());
        s.put("screen_on", ctx.getSystemService(PowerManager.class).isInteractive());
        try {
            s.put("brightness", Settings.System.getInt(ctx.getContentResolver(), Settings.System.SCREEN_BRIGHTNESS));
        } catch (Exception ignored) {}

        PackageInfo pkg = ctx.getPackageManager().getPackageInfo(ctx.getPackageName(), 0);
        s.put("app_version", pkg.versionName);
        s.put("app_version_code", pkg.getLongVersionCode());
        s.put("android", Build.VERSION.RELEASE);
        s.put("model", Build.MODEL);
        s.put("start_url", Config.startUrl(ctx));
        String err = Config.lastUpdateError(ctx);
        if (!err.isEmpty()) s.put("update_error", err);

        Ui u = ui;
        if (u != null) {
            CountDownLatch latch = new CountDownLatch(1);
            AtomicReference<String> url = new AtomicReference<>();
            main.post(() -> { url.set(u.currentUrl()); latch.countDown(); });
            latch.await(2, TimeUnit.SECONDS);
            if (url.get() != null) s.put("url", url.get());
        }
        return s;
    }

    private static byte[] readAll(InputStream in) throws java.io.IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        byte[] buf = new byte[8192];
        int n;
        while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
        return out.toByteArray();
    }
}
