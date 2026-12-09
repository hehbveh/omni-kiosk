# OMNI Room Kiosk

Locked-down Android tablet kiosk for the conference room booking site, with a remote
control dashboard and an iPhone app.

| Folder | What it is |
|---|---|
| `kiosk-app/` | Android kiosk app (WebView + device owner lock + remote agent). Built with plain SDK tools, no Gradle. |
| `kiosk-cloud/` | Cloudflare Pages site: dashboard (`public/`) and API (`functions/`), D1 database. |
| `KioskControl-iOS/` | Native SwiftUI iPhone/iPad app for the same dashboard API. |
| `tablet/` | adb helpers: the list of disabled packages and a script to undo it. |

APK builds are published as **[GitHub Releases](../../releases)**, one per version.

## Never in this repo

These stay on your machine (all are git-ignored). Keep a private backup of the first two:

- `kiosk-app/kiosk.keystore`: the app signing key. **If it's lost, the installed app can never be updated remotely again.**
- `kiosk-app/signing.local`: `KIOSK_KEYSTORE_PASS=...`, the keystore password.
- `kiosk-cloud/.secrets`: the tablet's `DEVICE_TOKEN` (also stored as a Cloudflare secret).
- The dashboard password lives only in Cloudflare (`ADMIN_TOKEN` secret).
- `backup/`: raw partition images from the tablet.

## Release a new kiosk app version

1. Change the code, then raise `android:versionCode` (and `versionName`) in `kiosk-app/AndroidManifest.xml`.
2. `kiosk-app/build.sh`
3. `kiosk-cloud/deploy.sh`: creates GitHub Release `v<name>-<code>` with the APK, writes `latest.json`, deploys the site.
4. Dashboard or iPhone app: **Install latest**. The tablet downloads the APK from the GitHub Release and installs it silently.

Android only installs an update signed with the same key, so the public APK can't be swapped for a malicious one.

## Dashboard

- URL: https://omni-kiosk-control.pages.dev
- Change the password: `npx wrangler@4 pages secret put ADMIN_TOKEN --project-name omni-kiosk-control`, then `kiosk-cloud/deploy.sh`.
- 10 wrong passwords from one IP lock that IP out for 15 minutes. Clear with
  `npx wrangler@4 d1 execute omni-kiosk --remote --command "DELETE FROM auth_fails"`.

## iPhone app → TestFlight

```bash
cd KioskControl-iOS
xcodebuild archive -project KioskControl.xcodeproj -scheme KioskControl -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/KioskControl.xcarchive -allowProvisioningUpdates
xcodebuild -exportArchive -archivePath build/KioskControl.xcarchive -exportOptionsPlist ExportOptions.plist \
  -exportPath build/export -allowProvisioningUpdates
```

## Tablet over USB

- Release the kiosk (removes device owner, unhides apps):
  `adb shell am broadcast -a com.omni.roomkiosk.RELEASE -n com.omni.roomkiosk/.ReleaseReceiver`
- Point a tablet at the server:
  `adb shell am broadcast -a com.omni.roomkiosk.CONFIGURE -n com.omni.roomkiosk/.ConfigReceiver --es server https://omni-kiosk-control.pages.dev --es token <DEVICE_TOKEN> --es name "'Room name'"`
- Locked out of adb entirely: Rockchip Loader mode (hold Volume Up while plugging in USB) and
  [rkdeveloptool](https://github.com/rockchip-linux/rkdeveloptool) can write a wipe command to the `misc` partition.
