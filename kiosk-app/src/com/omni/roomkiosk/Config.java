package com.omni.roomkiosk;

import android.content.Context;
import android.content.SharedPreferences;

/** Settings that can change at runtime (over USB or from the dashboard). */
final class Config {
    static final String DEFAULT_URL = "https://rooms.omnihealthcare.io/";

    private static SharedPreferences prefs(Context c) {
        return c.getApplicationContext().getSharedPreferences("kiosk", Context.MODE_PRIVATE);
    }

    static String startUrl(Context c) { return prefs(c).getString("start_url", DEFAULT_URL); }
    static void setStartUrl(Context c, String url) { prefs(c).edit().putString("start_url", url).apply(); }

    static String server(Context c) { return prefs(c).getString("server", ""); }
    static String token(Context c) { return prefs(c).getString("token", ""); }
    static String name(Context c) { return prefs(c).getString("name", ""); }

    static String lastUpdateError(Context c) { return prefs(c).getString("update_error", ""); }
    static void setLastUpdateError(Context c, String e) { prefs(c).edit().putString("update_error", e).apply(); }

    static void configure(Context c, String server, String token, String name, String url) {
        SharedPreferences.Editor e = prefs(c).edit();
        if (server != null) e.putString("server", server.replaceAll("/+$", ""));
        if (token != null) e.putString("token", token);
        if (name != null) e.putString("name", name);
        if (url != null) e.putString("start_url", url);
        e.apply();
    }

    private Config() {}
}
