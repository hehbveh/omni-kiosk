package com.omni.roomkiosk;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageInstaller;
import android.util.Log;

/** Receives the result of a self-update. On success the app has already been replaced. */
public class InstallReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        int status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -999);
        String msg = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE);
        Log.i(Kiosk.TAG, "install status=" + status + " " + msg);
        if (status != PackageInstaller.STATUS_SUCCESS) {
            Config.setLastUpdateError(context, "status " + status + ": " + msg);
        } else {
            Config.setLastUpdateError(context, "");
        }
    }
}
