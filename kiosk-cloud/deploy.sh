#!/bin/bash
# Copies the latest kiosk APK into the site and deploys to Cloudflare Pages.
set -euo pipefail
cd "$(dirname "$0")"
APP=../kiosk-app
VC=$(grep -o 'android:versionCode="[0-9]*"' $APP/AndroidManifest.xml | grep -o '[0-9]*')
VN=$(grep -o 'android:versionName="[^"]*"' $APP/AndroidManifest.xml | sed 's/.*="\(.*\)"/\1/')
FILE="omni-rooms-kiosk-$VC.apk"
rm -f public/apk/*.apk
cp $APP/build/omni-rooms-kiosk.apk "public/apk/$FILE"
printf '{"version_code":%s,"version_name":"%s","file":"%s"}\n' "$VC" "$VN" "$FILE" > public/apk/latest.json
npx wrangler@4 pages deploy --project-name omni-kiosk-control --branch main --commit-dirty=true
