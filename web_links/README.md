# PetLoop's link host

What lives at your PetLoop domain: the files that let shared links
(`https://<host>/p/<id>`) open inside the app, and the page people see when
they open a link on a phone without PetLoop.

| Path | What it is |
| --- | --- |
| `/p/<post id>` | A community post |
| `/g/<guide id>` | A guide |
| `/m/<meetup id>` | A walk or play meetup |
| `/join/<code>` | A household invitation |

These paths are public and live on in people's chats, so they never change.
The app turns them into its own pages (`lib/platform/petloop_links.dart`,
`lib/navigation/link_host.dart`). Deals keep the shop's own link.

Files in this folder:

- `.well-known/assetlinks.json`: Android checks it once when the app is
  installed (App Links). It names the app and its signing keys.
- `.well-known/apple-app-site-association`: iOS checks it (Universal
  Links). It names the app by Team ID and bundle id, and the paths.
- `index.html` (with `favicon.svg`): the fallback page, in English or Hebrew
  by the browser's language. It reads the path and says what was shared.
  For an invitation it also shows the code, which works in the app after
  installing. No data is loaded and nothing is tracked.
- `_headers` and `_redirects`: Cloudflare Pages and Netlify read these. They
  serve the association files as JSON, show the fallback page for every
  shared path, and keep the pages out of search engines.

## Setting it up (owner, once)

1. **Buy the domain**, for example at Cloudflare Registrar (sold at cost)
   or any registrar.
2. **Host this folder on Cloudflare Pages** (free): Workers & Pages →
   Create → Pages → Upload assets → upload the `web_links` folder. Then
   open the project's **Custom domains** and add your domain. If you bought
   the domain elsewhere, Cloudflare tells you which DNS records to add.
   Any static host with HTTPS works if it serves `/.well-known/` at the root
   with `Content-Type: application/json`. A GitHub Pages *project* site
   (`limishani.github.io/Pet_Companion`) cannot, because it lives under a
   path.
3. **Android: the signing keys' SHA-256.** In `assetlinks.json`, replace the
   two `REPLACE:...` values:
   - Play Console → the app → Test and release → App integrity → App
     signing: copy the *App signing key certificate* SHA-256 (Play signs
     what users install) and the *Upload key certificate* SHA-256.
   - Before the app is on Play, use the upload key only:
     `keytool -list -v -keystore <your upload keystore>` prints it.
   - To try links with a debug build, add this computer's debug key too:
     `keytool -list -v -keystore %USERPROFILE%\.android\debug.keystore -alias androiddebugkey`
     (the store password is `android`). Remove it before launch.
4. **iOS: the Team ID.** In `apple-app-site-association`, replace
   `REPLACE_TEAM_ID` with the Team ID from developer.apple.com →
   Membership. Then, in Xcode, Runner → Signing & Capabilities → +
   Capability → **Associated Domains**, add `applinks:<your domain>`. This
   writes `ios/Runner/Runner.entitlements`; commit that change.
5. **Tell the app the domain.** Add `"PETLOOP_LINK_HOST": "<your domain>"`
   (no `https://`, no slash) to `env.json`. Builds made with
   `--dart-define-from-file=env.json` then share links, and the Android
   build registers the domain itself (`android/app/build.gradle.kts`). The
   app refuses to start if the value is not a bare host name.
6. **Re-upload the folder** whenever `assetlinks.json` or
   `apple-app-site-association` changes.

The AI access consent page (`web_consent/`) needs a host too. It can live on
the same domain under `/oauth/consent/`.

## Checking it

- Open `https://<host>/.well-known/assetlinks.json` and
  `https://<host>/.well-known/apple-app-site-association` in a browser: both
  must show the JSON, with no redirect.
- Google's checker:
  `https://digitalassetlinks.googleapis.com/v1/statements:list?source.web.site=https://<host>&relation=delegate_permission/common.handle_all_urls`
- On an Android phone with the app installed:
  `adb shell pm get-app-links com.limi.pet_companion` should list the
  domain as `verified`. To re-check after fixing the file:
  `adb shell pm verify-app-links --re-verify com.limi.pet_companion`.
- On an iPhone, paste a link into Notes and tap it: PetLoop should open.
  Apple caches the file through its CDN, so a fix can take a day to show.
- Then share a post from the app to yourself in WhatsApp and tap the link.
  A friend who is signed out lands on the post after signing in.

Links typed into the browser's address bar, or opened from a page on the
same domain, stay in the browser. Both platforms work this way. The
fallback page's **Open in PetLoop** button covers that case on Android.
