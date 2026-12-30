# Practice Timer - Music Log (native iPad / iPhone)

This folder is a native Swift / SwiftUI app for practice timing and a music log. It lives only under `ios/` so the GitHub Pages site on `main` (`index.html`, `Code.gs`, and the rest of the web app) stays unchanged.

The app is iPad-first (landscape and portrait) and also runs on iPhone. It needs iPadOS / iOS 17 or newer. There are no paid third-party libraries.

- Bundle ID: `com.mereladybug.practicetimer`
- Team ID: `VG5W63QKRS`
- Display name: **Practice Timer**
- App Store Connect name: **Practice Timer - Music Log** (Apple ID `6852917150`)
- Version: `1.0` (build `2`, overridden in CI)

## What it does

- First launch opens a short setup wizard: add a musician, pick an instrument, then optionally set a daily goal and calendar posting. The wizard can be skipped and run again from Settings.
- Home cards for each saved musician + instrument, with today's progress toward the daily target.
- The clock runs only while the microphone hears instrument playing. Talking, silence, a steady hum, and the built-in metronome click do not count.
- Today's minutes are saved per musician + instrument by local calendar date, so a session can stop and resume later the same day.
- After 3 minutes of no sound (and only while the mic is healthy), practice saves and ends.
- Finish celebration shows the bundled `dad-celebrate.gif`, "Great job, NAME! You finished!", confetti, and Back Home.
- Settings (gear on the home screen):
  - Add, edit, and delete musicians and instruments, including a wide set of instrument presets and Other / custom.
  - Integrations: post each finished session (who, instrument, minutes) to a calendar you pick. Off by default. Calendar permission is requested only when this is turned on. Family wall displays such as Skylight can show calendars they already sync.
  - Save destination: local Documents storage (default), a Files / iCloud Drive folder, or a custom HTTP webhook that posts `{ "rows": [ ... ] }` in the same shape as `Code.gs`.
  - Audio sensitivity, music-vs-talking strictness, instrument presets, and a live diagnostic (dB, harmonicity / music confidence, Playing / Talking / Silence / Hum).

A fresh install starts with no musicians. Existing saved profiles and today's minutes are kept on upgrade.

The default log location is **Local App Storage**. Nothing is posted to a Google Sheet unless a grown-up pastes a webhook URL.

## Open and run on the Simulator (Mac)

1. Install Xcode from the Mac App Store (Xcode 16 or newer is fine).
2. Open `ios/PracticeTimer.xcodeproj` in Xcode.
3. Pick an iPad simulator (for example **iPad Pro 13-inch**).
4. Press Run (▶).

Command line:

```bash
cd ios
xcodebuild -project PracticeTimer.xcodeproj -scheme PracticeTimer \
  -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' \
  -configuration Debug build
```

Unit tests (Simulator, no signing):

```bash
cd ios
xcodebuild test -project PracticeTimer.xcodeproj -scheme PracticeTimer \
  -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' \
  CODE_SIGNING_ALLOWED=NO
```

If that simulator name is missing, list devices with `xcrun simctl list devices available` and substitute an installed iPad.

The Simulator microphone is unreliable on some Macs (CoreAudio can stall). Use a real iPad to calibrate Audio & Sensitivity. The clock, cards, metronome, settings, and celebration can still be checked in Simulator.

## Install onto an iPad with Xcode (paid team)

1. On the Mac, open **Xcode → Settings → Accounts** and sign in with the Apple ID for team `VG5W63QKRS`.
2. Plug the iPad into the Mac with a cable. Unlock the iPad and tap **Trust** if asked.
3. Open `ios/PracticeTimer.xcodeproj`.
4. Select the **PracticeTimer** target → **Signing & Capabilities**.
   - Check **Automatically manage signing**.
   - Set **Team** to the paid team (`VG5W63QKRS`).
   - Confirm the bundle identifier is `com.mereladybug.practicetimer`.
5. In the toolbar, choose your **iPad** (not a simulator) as the run destination.
6. Press Run (▶). The first time, Xcode may ask you to enable Developer Mode on the iPad: **Settings → Privacy & Security → Developer Mode**.
7. Allow the microphone when the app asks, so it can hear practice.

## TestFlight (paid Apple Developer account)

App Store Connect is already set up for **Practice Timer - Music Log** (Apple ID `6852917150`) with bundle ID `com.mereladybug.practicetimer`. Do not submit the app for App Store review just to use TestFlight.

### Upload from Xcode

1. Sign in to Xcode with team `VG5W63QKRS` (**Xcode → Settings → Accounts**).
2. Select the PracticeTimer target → **Signing & Capabilities** → Team = `VG5W63QKRS`, bundle ID `com.mereladybug.practicetimer`.
3. In Xcode, set the destination to **Any iOS Device (arm64)**.
4. **Product → Archive**. When the Organizer opens, choose **Distribute App → App Store Connect → Upload**.
5. In App Store Connect, open the app → **TestFlight**, wait for processing, add an internal tester, and install **TestFlight** on the iPad to download the build.

`ITSAppUsesNonExemptEncryption` is `false` in `Info.plist`, so export compliance should not stall the upload.

### Upload from GitHub Actions

The workflow `.github/workflows/ios-testflight.yml` is manual only (`workflow_dispatch`) and runs on the `xcode-27` runner (Xcode 27 / iOS 27 SDK). Pull requests run `.github/workflows/ios-ci.yml` to build and test without uploading. These repository secrets are used only by the TestFlight workflow:

- `ASC_KEY_ID`
- `ASC_ISSUER_ID`
- `ASC_PRIVATE_KEY_B64`
- `APPLE_TEAM_ID`

To upload:

1. Open the repository on GitHub → **Actions** → **iOS TestFlight** → **Run workflow**.
2. Optionally enter a `build_number`. If left blank, the workflow uses the GitHub run number as `CURRENT_PROJECT_VERSION`.
3. The job archives the app, exports with `ios/ExportOptions.plist` (`method: app-store-connect`, `destination: upload`, automatic signing, team `VG5W63QKRS`), and uploads to TestFlight.
4. After processing in App Store Connect, install the build from the TestFlight app on the iPad.

## Regenerating the Xcode project

The committed `PracticeTimer.xcodeproj` opens directly in Xcode. If you change `ios/project.yml`, regenerate with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
cd ios
xcodegen generate
```

## Privacy

Sound is analyzed live on the device. The app does not record or upload audio. Only practice minutes (musician, instrument, times) are written to the save destination you choose. Calendar posting happens only if you turn that integration on and pick a calendar.
