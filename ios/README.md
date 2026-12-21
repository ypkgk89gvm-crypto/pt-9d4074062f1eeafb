# Wagner Practice Timer (native iPad / iPhone)

This folder is a native Swift / SwiftUI app for the Wagner kids' practice timer. It lives only under `ios/` so the GitHub Pages site on `main` (`index.html`, `Code.gs`, and the rest of the web app) stays unchanged.

The app is iPad-first (landscape and portrait) and also runs on iPhone. It needs iPadOS / iOS 17 or newer. There are no paid third-party libraries.

## What it does

- Home cards for each saved kid + instrument, with today's progress toward the daily target.
- The clock runs only while the microphone hears instrument playing. Talking, silence, a steady hum, and the built-in metronome click do not count.
- Today's minutes are saved per kid + instrument by local calendar date, so a session can stop and resume later the same day.
- After 3 minutes of no sound (and only while the mic is healthy), practice saves and ends.
- Finish celebration shows the bundled `dad-celebrate.gif`, "Great job, NAME! You finished!", confetti, and Back Home.
- Parent settings (gear on the home screen):
  - Save destination: local Documents storage (default), a Files / iCloud Drive folder, or a custom HTTP webhook that posts `{ "rows": [ ... ] }` in the same shape as `Code.gs`.
  - Add, edit, and delete kids and instruments.
  - Audio sensitivity, music-vs-talking strictness, instrument presets, and a live diagnostic (dB, harmonicity / music confidence, Playing / Talking / Silence / Hum).

On first launch the app seeds the family defaults:

- Abram · Piano (40 min)
- Abram · Trumpet (25 min)
- Eden · Piano (20 min)
- Ellis · Violin (20 min)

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
  -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)'
```

If that simulator name is missing, list devices with `xcrun simctl list devices available` and substitute an installed iPad.

The Simulator microphone is unreliable on some Macs (CoreAudio can stall). Use a real iPad to calibrate Audio & Sensitivity. The clock, cards, metronome, settings, and celebration can still be checked in Simulator.

## Install onto Richard's iPad with a free Apple ID (cable)

A free Apple ID can install the app for personal use. The install lasts about 7 days, then you run it from Xcode again. No paid developer account is required for this path.

1. On the Mac, open **Xcode → Settings → Accounts** and sign in with the Apple ID you use on the iPad.
2. Plug the iPad into the Mac with a cable. Unlock the iPad and tap **Trust** if asked.
3. Open `ios/PracticeTimer.xcodeproj`.
4. Select the **PracticeTimer** target → **Signing & Capabilities**.
   - Check **Automatically manage signing**.
   - Set **Team** to your Personal Team (the free Apple ID).
   - If Xcode says the bundle id is taken, change `com.wagner.practicetimer` to something unique such as `com.richard.wagnertimer`.
5. In the toolbar, choose your **iPad** (not a simulator) as the run destination.
6. Press Run (▶). The first time, Xcode may ask you to enable Developer Mode on the iPad: **Settings → Privacy & Security → Developer Mode**.
7. On the iPad, if the app will not open: **Settings → General → VPN & Device Management** → trust the developer certificate for your Apple ID.
8. Allow the microphone when the app asks, so it can hear practice.

## TestFlight (paid Apple Developer account)

Use this only after you already have a paid Apple Developer Program membership. Do not enroll from this project.

1. Sign in to Xcode with the paid team (**Xcode → Settings → Accounts**).
2. Select the PracticeTimer target → **Signing & Capabilities** → Team = your paid team. Keep or adjust the bundle identifier so it is unique in that team.
3. In [App Store Connect](https://appstoreconnect.apple.com), create an app record with that bundle id (iOS platform). You do not need to submit it for App Store review to use TestFlight.
4. In Xcode, set the destination to **Any iOS Device (arm64)**.
5. **Product → Archive**. When the Organizer opens, choose **Distribute App → App Store Connect → Upload**.
6. In App Store Connect, open the app → **TestFlight**, wait for processing, add Richard as an internal tester, and install **TestFlight** on the iPad to download the build.

## Regenerating the Xcode project

The committed `PracticeTimer.xcodeproj` opens directly in Xcode. If you change `ios/project.yml`, regenerate with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
cd ios
xcodegen generate
```

## Privacy

Sound is analyzed live on the device. The app does not record or upload audio. Only practice minutes (kid, instrument, times) are written to the save destination you choose.
