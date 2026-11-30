# Building and shipping WeGotPets for iPhone from the Mac

The day-to-day work stays on Windows. The Mac is the **build-and-ship
station**: it pulls the code from GitHub, signs it with the Apple Developer
account, puts it on the test iPhone and uploads it to TestFlight and the App
Store. Code goes from Windows to the Mac **only through git**. Do not edit on
both machines at once.

What the app already has for iOS (bundle id, permission texts, push
entitlement, Associated Domains, the unsigned cloud build) is listed in
[IOS.md](IOS.md). This file is the order to do things in on the Mac.

All commands below go in the Mac's **Terminal** app.

---

## Part A: once, before anything else

### A1. Decide the bundle id (it is permanent)

The project uses `com.limi.petCompanion`. Once a build is uploaded to App
Store Connect, the bundle id of that app **can never change**. If you want a
different one (for example `com.getwegotpets.app`), change it on Windows
first, in every place it appears:

- `ios/Runner.xcodeproj/project.pbxproj` (`PRODUCT_BUNDLE_IDENTIFIER`, 3
  places for Runner, 3 for RunnerTests)
- the iOS app in Firebase (step C2)
- `web_links/` (the `apple-app-site-association` file lists `<TeamID>.<bundle id>`)

Android's `applicationId` is separate and does not have to match.

### A2. Set up the Mac

1. **Xcode**: open it once, accept the licence, let it install the iOS
   platform (Xcode → Settings → Components if it does not offer).
2. **Apple account in Xcode**: Xcode → Settings → Accounts → **+** → Apple
   ID → your developer account. Your team appears with the role
   "Account Holder". Note the **Team ID** (10 characters): you need it in C3.
3. **Flutter**: use the version the branch builds with: the
   `flutter-version` in `.github/workflows/ios.yml` of that branch. Using
   [fvm](https://fvm.app) makes switching between versions easy.
4. Check everything:
   ```bash
   flutter doctor -v
   ```
   The *Xcode* and *CocoaPods* sections must be green. If CocoaPods is
   missing: `brew install cocoapods`.
5. **GitHub and the code**:
   ```bash
   gh auth login
   cd ~ && mkdir -p Work && cd Work
   gh repo clone <owner>/<repo> pet_companion
   cd pet_companion
   ```
6. **Secrets (never through git)**: copy `env.json` from the Windows
   checkout into the root of the Mac checkout (AirDrop, USB stick or a
   password manager note). It is in `.gitignore`. Later the APNs `.p8` key
   and `GoogleService-Info.plist` follow the same rule: keep them **outside**
   the repository folder.

### A3. Set up the iPhone

1. Connect it to the Mac with a cable, unlock it, tap **Trust** and enter
   the phone's passcode.
2. Open Xcode → Window → **Devices and Simulators** and wait until the phone
   finishes "preparing" (it can take a few minutes the first time).
3. On the phone: Settings → Privacy & Security → **Developer Mode** → on →
   restart → confirm. (The switch only appears after step 2.)

---

## Part B: once, at Apple (in the browser)

1. **App ID**: developer.apple.com → Certificates, Identifiers & Profiles →
   Identifiers → **+** → App IDs → App → bundle id from A1 (explicit, not
   wildcard). Under Capabilities tick:
   - **Push Notifications**
   - **Associated Domains**

   Without these two, signing fails, because `ios/Runner/Runner.entitlements`
   asks for both.
2. **App Store Connect app**: appstoreconnect.apple.com → Apps → **+** →
   New App → iOS, name WeGotPets, primary language, the bundle id from step 1,
   SKU `wegotpets`.
3. **Internal testers**: App Store Connect → Users and Access: you are
   already a user. In the app → TestFlight → Internal Testing → **+** create a
   group and add yourself (and anyone else on the team).

---

## Part C: once, in the project on the Mac

### C1. Open the project in Xcode

```bash
flutter pub get
cd ios && pod install && cd ..
open ios/Runner.xcworkspace
```

Always open **`Runner.xcworkspace`**, never `Runner.xcodeproj` (the workspace
includes the CocoaPods plugins; the project alone does not build).

The repository has no `ios/Podfile` yet: Flutter writes one (and
`ios/Podfile.lock`) the first time it builds on a Mac. If `pod install`
says there is no Podfile, run `flutter build ios --no-codesign
--dart-define-from-file=env.json` once first. Commit both files with the C2
change so every Mac build uses the same plugin versions.

### C2. Signing

In Xcode: the left panel → **Runner** (blue icon) → target **Runner** →
**Signing & Capabilities**:

- *Automatically manage signing*: on.
- *Team*: your team.
- Check the Debug, Release and Profile tabs at the top: all three must show
  your team and no red error.
- Under the capabilities you should see **Push Notifications** and
  **Associated Domains** (`applinks:getpetloop.com`). They come from
  `Runner.entitlements`, so do not add them twice.

Xcode now creates the certificate and provisioning profiles by itself and
writes `DEVELOPMENT_TEAM = <TeamID>` into `project.pbxproj`. **Commit that
change and push it** so the cloud build and the Windows checkout get it (the
Team ID is not a secret).

In the same commit, replace `REPLACE_TEAM_ID` in
`web_links/.well-known/apple-app-site-association` with the Team ID, and
redeploy that file to `getpetloop.com`; until then, shared links open
Safari instead of the app.

### C3. Hebrew permission texts (only possible on a Mac)

Step 5 of [IOS.md](IOS.md): in Xcode, File → New → File → *Strings File*
named `InfoPlist.strings` in the Runner group, then in the right-hand panel
**Localize…** → Hebrew. Put the Hebrew versions of the
`NS…UsageDescription` texts from `Info.plist` in it, as
`"NSCameraUsageDescription" = "…";`. Commit it together with the
`project.pbxproj` change Xcode makes.

### C4. Push notifications

Step 4 of [IOS.md](IOS.md) (APNs key, Firebase iOS app, `FIREBASE_IOS_*`
values in `env.json`). Without it the app works, just without push.

---

## Part D: on the iPhone (every time you want to try a build)

```bash
git pull
flutter pub get
flutter devices                       # the iPhone must be listed
flutter run -d <iphone id> --release --dart-define-from-file=env.json
```

- `--release` lets the app keep working after the cable is pulled. A debug
  build on a real iPhone only starts while the Mac is attached.
- For hot reload while fixing an iOS-only bug, use plain `flutter run -d <id>
  --dart-define-from-file=env.json` (debug).
- Test list: step 6 of [IOS.md](IOS.md).

---

## Part E: TestFlight (every release)

1. **Set the version on Windows, not on the Mac.** The app's version is
   `[year].[month].[day].[build]` (for example `2026.11.29.4`), written in
   `pubspec.yaml` as `version: 2026.11.29+4`. The build number is **one
   counter for Android and iPhone** and never resets (see "Version number"
   in the README). If the Mac and Windows both raised it, they could hand
   out the same number twice. So on Windows:
   ```powershell
   dart run tool/bump_version.dart
   git add pubspec.yaml
   git commit -m "Set version 2026.11.29.4"   # the version it printed
   git push
   ```
   An Android build made from the same commit gets the same version, so both
   phones show the same version for one release.
2. On the Mac, pull that commit, check the version and make sure the tests
   pass:
   ```bash
   git checkout main && git pull
   dart run tool/bump_version.dart --check   # only prints it, changes nothing
   flutter pub get
   flutter analyze && flutter test
   ```
3. Build. `flutter build ipa` takes the version from `pubspec.yaml`: the date
   becomes the version people see (`CFBundleShortVersionString`, at most
   three numbers, which is why the build is kept apart) and the build becomes
   `CFBundleVersion`:
   ```bash
   flutter build ipa --release --dart-define-from-file=env.json
   ```
   Apple accepts an upload only if its build number is **higher than every
   earlier upload**. The counter only grows, so that holds as long as each
   upload is preceded by step 1. Gaps (numbers used only by Android builds)
   do not matter.

   *Branch without `tool/bump_version.dart`* (it came with
   `test/share-sheet-on-3.50`): set `version:` in `pubspec.yaml` by hand on
   Windows to today's date and a build number higher than the last one
   uploaded to either store, then continue as above.
4. Upload `build/ios/ipa/WeGotPets.ipa` (or the `.ipa` you find there) with
   Apple's **Transporter** app (free, Mac App Store): sign in, drag the
   file in, **Deliver**. Alternative: Xcode → Window → Organizer → the
   archive from `build/ios/archive/` → Distribute App.
5. After 5–30 minutes the build appears in App Store Connect → TestFlight
   with status *Ready to Test* (the export compliance answer is already in
   `Info.plist`, so it does not stop there). Internal testers get it in the
   **TestFlight** app on the iPhone, with no Apple review.

---

## Part F: the first public App Store release

On top of the TestFlight build, App Store review requires:

- **Account deletion inside the app** (any app that has sign-up).
- **Privacy policy URL** and the *App Privacy* answers (what data is
  collected: email, photos, location for walks, and so on).
- **Screenshots** at least for the 6.9″ iPhone (simulator: iPhone 16 Pro
  Max or newer, `Cmd+S` saves one).
- Description, keywords, support URL, age rating, category.
- A **demo account** for the reviewer (App Review Information), because the
  app needs sign-in.
- Sign in with Apple only if the app offers Google/Facebook sign-in.

Then in the app's version page pick the TestFlight build → **Add for
Review** → Submit. Review usually takes 1–2 days; a rejection comes with a
reason, so fix it and resubmit.

---

## When something goes wrong

| Message | What it means / what to do |
|---|---|
| *Signing for "Runner" requires a development team* | C2: pick the team in Signing & Capabilities. |
| *No profiles for 'com.…' were found* | The App ID does not exist yet (B1), or automatic signing is off. |
| *Provisioning profile doesn't include the aps-environment / associated-domains entitlement* | Tick Push Notifications and Associated Domains on the App ID (B1), then in Xcode untick and retick *Automatically manage signing*. |
| *CocoaPods not installed* or pod errors | `brew install cocoapods`, then `cd ios && pod repo update && pod install`. |
| *Developer Mode disabled* | A3 step 3. |
| *Untrusted Developer* on the phone | Settings → General → VPN & Device Management → your account → Trust. |
| Upload: *The bundle version must be higher than the previously uploaded version* | The version was not raised since the last upload: E1 on Windows (`bump_version.dart`, commit, push), then E2 and E3 again on the Mac. |
| *Could not find a Flutter version …* or odd build errors after switching branch | Wrong Flutter version for that branch (A2 step 3), then `flutter clean && flutter pub get`. |

---

## Claude Code and Codex on the Mac

Run them from the Mac checkout. They follow the **Mac release machine**
section of [AGENTS.md](../AGENTS.md): they may run the commands in this file
and read and fix build errors; they leave Apple sign-ins, certificates,
passwords, 2FA codes and the actual upload or submission to you.

Claude's personal settings and memory on Windows do not travel to the Mac.
Whatever an agent on the Mac must know has to be in the repository (this
file, `AGENTS.md`, `docs/IOS.md`).

## Later: automatic TestFlight from GitHub

After one release has gone through Part E by hand, `ios.yml` can do it on
every push to `main`: create an **App Store Connect API key** (Users and
Access → Integrations → Keys), add it and the Team ID as GitHub secrets,
build with `flutter build ipa` instead of `--no-codesign`, and upload with
`xcrun altool` or fastlane. The Mac is then only needed for trying builds
on the phone and for Xcode-only changes.
