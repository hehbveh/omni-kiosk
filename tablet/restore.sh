#!/bin/bash
# Re-enables everything disabled for kiosk speed-up and resets animations.
cd "$(dirname "$0")"  # nuke_list.txt lives next to this script
while read p; do adb shell pm enable "$p" < /dev/null; done < nuke_list.txt
adb shell settings put global window_animation_scale 1
adb shell settings put global transition_animation_scale 1
adb shell settings put global animator_duration_scale 1
adb shell svc bluetooth enable
# Google Play Services / Play Store were removed for user 0; bring them back:
for p in com.android.vending com.google.android.gms com.google.android.gsf com.google.android.gmsintegration com.google.android.configupdater com.google.android.onetimeinitializer; do adb shell cmd package install-existing "$p"; done
for p in com.google.android.gms com.android.vending com.google.android.gsf; do adb shell pm unsuspend --user 0 $p; adb shell cmd appops set $p RUN_ANY_IN_BACKGROUND allow; adb shell cmd appops set $p RUN_IN_BACKGROUND allow; adb shell am set-standby-bucket $p active; done
adb shell settings put global package_verifier_enable 1
