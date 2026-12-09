#!/bin/bash
# Builds kiosk APK with plain SDK tools (no Gradle). Output: build/omni-rooms-kiosk.apk
set -euo pipefail
cd "$(dirname "$0")"
SDK="${ANDROID_HOME:-/opt/homebrew/share/android-commandlinetools}"
BT="$(ls -d "$SDK"/build-tools/* | sort -V | tail -1)"
JAR="$SDK/platforms/android-35/android.jar"
rm -rf build && mkdir -p build/res build/gen build/classes build/dex

"$BT/aapt2" compile --dir res -o build/res/res.zip
"$BT/aapt2" link -I "$JAR" --manifest AndroidManifest.xml \
  --min-sdk-version 30 --target-sdk-version 35 \
  --java build/gen -o build/unsigned.apk build/res/res.zip

javac -source 17 -target 17 -nowarn -Xlint:-options -classpath "$JAR" -d build/classes \
  $(find src build/gen -name '*.java')
"$BT/d8" --release --min-api 30 --lib "$JAR" --output build/dex $(find build/classes -name '*.class')
(cd build/dex && zip -q -j ../unsigned.apk classes.dex)

"$BT/zipalign" -f -p 4 build/unsigned.apk build/aligned.apk
# Signing key + password never go in git. The password comes from the environment
# or from signing.local (KIOSK_KEYSTORE_PASS=...), both kept out of the repo.
KS=kiosk.keystore
[ -f signing.local ] && . ./signing.local
: "${KIOSK_KEYSTORE_PASS:?Set KIOSK_KEYSTORE_PASS or create signing.local}"
export KIOSK_KEYSTORE_PASS
if [ ! -f "$KS" ]; then
  echo "No $KS found. Restore it from your private backup: every update must be signed with the same key." >&2
  exit 1
fi
"$BT/apksigner" sign --ks "$KS" --ks-pass env:KIOSK_KEYSTORE_PASS --ks-key-alias kiosk \
  --out build/omni-rooms-kiosk.apk build/aligned.apk
"$BT/apksigner" verify build/omni-rooms-kiosk.apk && ls -lh build/omni-rooms-kiosk.apk
