package com.omni.roomkiosk;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

public class ReleaseReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        Kiosk.release(context);
    }
}
