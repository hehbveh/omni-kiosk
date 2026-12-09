package com.omni.roomkiosk;

import android.app.Activity;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.net.ConnectivityManager;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.os.BatteryManager;
import android.view.Gravity;
import android.widget.FrameLayout;
import android.widget.TextView;

/**
 * Small battery + Wi-Fi pill in the bottom-right corner, plus a full-width
 * warning bar when the battery is low and the tablet is not plugged in.
 * Neither view takes touches, so the page underneath stays fully usable.
 */
final class StatusOverlay {
    static final int LOW_PCT = 20;
    static final int CRITICAL_PCT = 10;

    private final Activity activity;
    private final TextView pill;
    private final TextView banner;
    private final ConnectivityManager cm;

    private int level = -1;
    private boolean plugged = false;
    private boolean online = false;

    private final BroadcastReceiver batteryReceiver = new BroadcastReceiver() {
        @Override
        public void onReceive(Context c, Intent i) {
            int lvl = i.getIntExtra(BatteryManager.EXTRA_LEVEL, -1);
            int scale = i.getIntExtra(BatteryManager.EXTRA_SCALE, 100);
            level = (lvl >= 0 && scale > 0) ? Math.round(lvl * 100f / scale) : -1;
            plugged = i.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0;
            render();
        }
    };

    private final ConnectivityManager.NetworkCallback netCallback = new ConnectivityManager.NetworkCallback() {
        @Override
        public void onCapabilitiesChanged(Network n, NetworkCapabilities caps) {
            setOnline(caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED));
        }

        @Override
        public void onLost(Network n) {
            setOnline(false);
        }
    };

    StatusOverlay(Activity activity, FrameLayout root) {
        this.activity = activity;
        this.cm = activity.getSystemService(ConnectivityManager.class);

        pill = new TextView(activity);
        pill.setTextSize(13);
        pill.setTextColor(Color.WHITE);
        pill.setPadding(dp(10), dp(4), dp(10), dp(4));
        pill.setClickable(false);
        pill.setFocusable(false);
        FrameLayout.LayoutParams plp = new FrameLayout.LayoutParams(-2, -2);
        plp.gravity = Gravity.BOTTOM | Gravity.END;
        plp.setMargins(0, 0, dp(10), dp(10));
        root.addView(pill, plp);

        banner = new TextView(activity);
        banner.setTextSize(16);
        banner.setTextColor(Color.WHITE);
        banner.setGravity(Gravity.CENTER);
        banner.setPadding(dp(16), dp(10), dp(16), dp(10));
        banner.setClickable(false);
        banner.setFocusable(false);
        banner.setVisibility(TextView.GONE);
        FrameLayout.LayoutParams blp = new FrameLayout.LayoutParams(-1, -2);
        blp.gravity = Gravity.TOP;
        root.addView(banner, blp);
    }

    void start() {
        Intent sticky = activity.registerReceiver(batteryReceiver,
                new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
        if (sticky != null) batteryReceiver.onReceive(activity, sticky);
        try { cm.registerDefaultNetworkCallback(netCallback); } catch (Exception ignored) {}
        NetworkCapabilities caps = cm.getNetworkCapabilities(cm.getActiveNetwork());
        setOnline(caps != null && caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED));
    }

    void stop() {
        try { activity.unregisterReceiver(batteryReceiver); } catch (Exception ignored) {}
        try { cm.unregisterNetworkCallback(netCallback); } catch (Exception ignored) {}
    }

    private void setOnline(boolean value) {
        activity.runOnUiThread(() -> { online = value; render(); });
    }

    private void render() {
        String batt = level < 0 ? "Battery ?" : ("Battery " + level + "%");
        if (plugged) batt += " ⚡";
        String net = online ? "Wi-Fi ✓" : "No internet";
        pill.setText(batt + "   ·   " + net);

        int color;
        if (!online || (level >= 0 && level <= CRITICAL_PCT && !plugged)) color = 0xE6C62828;  // red
        else if (level >= 0 && level <= LOW_PCT && !plugged) color = 0xE6E08A00;           // amber
        else color = 0x99000000;                                                           // quiet
        GradientDrawable bg = new GradientDrawable();
        bg.setCornerRadius(dp(14));
        bg.setColor(color);
        pill.setBackground(bg);

        boolean low = level >= 0 && level <= LOW_PCT && !plugged;
        if (low) {
            banner.setText(level <= CRITICAL_PCT
                    ? "Battery critically low (" + level + "%). Plug in the tablet now or it will turn off."
                    : "Battery low (" + level + "%). Please plug in the tablet.");
            banner.setBackgroundColor(level <= CRITICAL_PCT ? 0xF2C62828 : 0xF2E08A00);
            banner.setVisibility(TextView.VISIBLE);
        } else {
            banner.setVisibility(TextView.GONE);
        }
    }

    private int dp(float v) {
        return Math.round(v * activity.getResources().getDisplayMetrics().density);
    }
}
