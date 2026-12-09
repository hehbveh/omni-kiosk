#!/bin/bash
# Publishes the current kiosk APK as a GitHub Release, points latest.json at it,
# and deploys the dashboard/API to Cloudflare Pages.
set -euo pipefail
cd "$(dirname "$0")"

REPO=hehbveh/omni-kiosk
APP=../kiosk-app
APK=$APP/build/omni-rooms-kiosk.apk
VC=$(grep -o 'android:versionCode="[0-9]*"' $APP/AndroidManifest.xml | grep -o '[0-9]*')
VN=$(grep -o 'android:versionName="[^"]*"' $APP/AndroidManifest.xml | sed 's/.*="\(.*\)"/\1/')
FILE="omni-rooms-kiosk-$VC.apk"
TAG="v$VN-$VC"

# Use the hehbveh GitHub account for this repo without changing the active gh account.
export GH_TOKEN="${GH_TOKEN:-$(gh auth token -u hehbveh)}"

[ -f "$APK" ] || { echo "Build the app first: $APP/build.sh" >&2; exit 1; }

if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
  echo "Release $TAG already exists; keeping its APK (raise versionCode to publish a new one)."
else
  cp "$APK" "/tmp/$FILE"
  SHA=$(shasum -a 256 "/tmp/$FILE" | cut -d' ' -f1)
  gh release create "$TAG" "/tmp/$FILE" --repo "$REPO" --target main \
    --title "Kiosk app $VN (build $VC)" \
    --notes "Android kiosk app version $VN, versionCode $VC.

SHA-256: \`$SHA\`

Installed on tablets from the dashboard with **Install latest**. Android only accepts it on a tablet running an app signed with the same key."
  rm -f "/tmp/$FILE"
fi
URL="https://github.com/$REPO/releases/download/$TAG/$FILE"

# latest.json: url = GitHub Release (what tablets download). The same file is also
# served from Pages at /apk/<file> for older dashboard/app versions that only read `file`.
rm -f public/apk/*.apk
cp "$APK" "public/apk/$FILE"
printf '{"version_code":%s,"version_name":"%s","file":"%s","url":"%s","release":"https://github.com/%s/releases/tag/%s"}\n' \
  "$VC" "$VN" "$FILE" "$URL" "$REPO" "$TAG" > public/apk/latest.json

npx wrangler@4 pages deploy --project-name omni-kiosk-control --branch main --commit-dirty=true
