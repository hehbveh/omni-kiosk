package com.omni.roomkiosk;

import android.app.admin.DevicePolicyManager;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.UserManager;
import android.provider.Settings;
import android.util.Log;

/** Device-owner lockdown, applied on every launch and undone by ReleaseReceiver. */
final class Kiosk {
    static final String TAG = "RoomKiosk";

    /** Heavy packages Android keeps restoring at boot; hidden while we are device owner. */
    static final String[] HIDE = {
        "com.google.android.gms",
        "com.google.android.gsf",
        "com.android.vending",
        "com.google.android.gmsintegration",
        "com.google.android.configupdater",
        "com.google.android.onetimeinitializer",
        "com.google.android.gms.supervision",
        "com.google.android.gms.location.history",
    };

    static final String[] RESTRICTIONS = {
        UserManager.DISALLOW_SAFE_BOOT,
        UserManager.DISALLOW_ADD_USER,
        UserManager.DISALLOW_SYSTEM_ERROR_DIALOGS,
    };

    static ComponentName admin(Context c) {
        return new ComponentName(c, AdminReceiver.class);
    }

    static boolean isOwner(Context c) {
        DevicePolicyManager dpm = c.getSystemService(DevicePolicyManager.class);
        return dpm.isDeviceOwnerApp(c.getPackageName());
    }

    static void lockDown(Context c) {
        DevicePolicyManager dpm = c.getSystemService(DevicePolicyManager.class);
        ComponentName a = admin(c);
        String pkg = c.getPackageName();

        // SystemUI is allowed so the "Allow USB debugging?" prompt can still appear
        // over the kiosk. Without it a forgotten computer can only get back in by
        // factory reset.
        dpm.setLockTaskPackages(a, new String[] {pkg, "com.android.systemui"});
        dpm.setLockTaskFeatures(a, DevicePolicyManager.LOCK_TASK_FEATURE_NONE);

        IntentFilter home = new IntentFilter(Intent.ACTION_MAIN);
        home.addCategory(Intent.CATEGORY_HOME);
        home.addCategory(Intent.CATEGORY_DEFAULT);
        dpm.addPersistentPreferredActivity(a, home, new ComponentName(c, MainActivity.class));

        try { dpm.setKeyguardDisabled(a, true); } catch (Exception e) { Log.w(TAG, "keyguard", e); }
        try { dpm.setStatusBarDisabled(a, true); } catch (Exception e) { Log.w(TAG, "statusbar", e); }
        try {
            // AC | USB | wireless: stay awake while powered
            dpm.setGlobalSetting(a, Settings.Global.STAY_ON_WHILE_PLUGGED_IN, "7");
        } catch (Exception e) { Log.w(TAG, "stay_on", e); }

        for (String r : RESTRICTIONS) {
            try { dpm.addUserRestriction(a, r); } catch (Exception e) { Log.w(TAG, r, e); }
        }
        for (String p : HIDE) {
            try {
                boolean ok = dpm.setApplicationHidden(a, p, true);
                Log.i(TAG, "hide " + p + " -> " + ok);
            } catch (Exception e) { Log.w(TAG, "hide " + p, e); }
        }
    }

    static void release(Context c) {
        DevicePolicyManager dpm = c.getSystemService(DevicePolicyManager.class);
        ComponentName a = admin(c);
        if (!dpm.isDeviceOwnerApp(c.getPackageName())) return;

        for (String p : HIDE) {
            try { dpm.setApplicationHidden(a, p, false); } catch (Exception ignored) {}
        }
        for (String r : RESTRICTIONS) {
            try { dpm.clearUserRestriction(a, r); } catch (Exception ignored) {}
        }
        try { dpm.setKeyguardDisabled(a, false); } catch (Exception ignored) {}
        try { dpm.setStatusBarDisabled(a, false); } catch (Exception ignored) {}
        dpm.clearPackagePersistentPreferredActivities(a, c.getPackageName());
        dpm.setLockTaskPackages(a, new String[0]); // drops us out of lock task
        dpm.clearDeviceOwnerApp(c.getPackageName());
        Log.i(TAG, "kiosk released");
    }

    private Kiosk() {}
}
