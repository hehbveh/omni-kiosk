package com.omni.roomkiosk;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.util.Log;

/**
 * Set up remote control over USB (only the adb shell holds DUMP):
 *   adb shell am broadcast -a com.omni.roomkiosk.CONFIGURE -n com.omni.roomkiosk/.ConfigReceiver \
 *     --es server https://x.pages.dev --es token SECRET --es name "Lobby tablet"
 */
public class ConfigReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent i) {
        Config.configure(context, i.getStringExtra("server"), i.getStringExtra("token"),
                i.getStringExtra("name"), i.getStringExtra("url"));
        Log.i(Kiosk.TAG, "configured server=" + Config.server(context) + " name=" + Config.name(context));
        Agent.get(context).start();
        Agent.get(context).pokeNow();
        setResultData("ok");
    }
}
