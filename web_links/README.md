# WeGotPets' link host

What lives at your WeGotPets domain: the files that let shared links
(`https://<host>/p/<id>`) open inside the app, and the page people see when
they open a link on a phone without WeGotPets.

| Path | What it is |
| --- | --- |
| `/p/<post id>` | A community post |
| `/g/<guide id>` | A guide |
| `/m/<meetup id>` | A walk or play meetup |
| `/join/<code>` | A household invitation |

These paths are public and live on in people's chats, so they never change.
The app turns them into its own pages (`lib/platform/wegotpets_links.dart`,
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

The domain is still **getpetloop.com** (bought 21 November 2026, under the
app's old name). The app is now WeGotPets; moving the links to a WeGotPets
domain is a separate step (the app, the entitlement and `assetlinks.json`
change together), and `getpetloop.com` should then keep redirecting so
links already shared keep working. The iOS entitlement
already names it (`applinks:getpetloop.com` in
`ios/Runner/Runner.entitlements`). Do the steps in this order: the app must
not share links before the site answers, or friends get dead links.

1. **Buy it at Cloudflare.** dash.cloudflare.com → Domain Registration →
   Register Domains → search `getpetloop.com` → buy (about USD 10 a year,
   privacy included). Turn on auto-renew: a lapsed domain can be bought by
   anyone, and the invitation links would then go to them.
2. **Put this folder on it.** Workers & Pages → Create → Pages → Upload
   assets → name the project `getwegotpets` → upload the `web_links` folder.
   Then the project's **Custom domains** → Set up a domain → `getpetloop.com`.
   Because the domain is at Cloudflare, it connects by itself in minutes.
3. **Check it answers** (see "Checking it" below): the fallback page at
   `https://getpetloop.com/p/test`, and both files under `/.well-known/`.
4. **Android: the signing keys' SHA-256.** Done 21 November 2026:
   `assetlinks.json` lists the upload key (alias `upload`, made 8 October
   2026) and this computer's debug key. Add Play's *App signing key* once
   the app is on Google Play, and drop the debug key before launch:
   - Play Console → the app → Test and release → App integrity → App
     signing: copy the *App signing key certificate* SHA-256 (Play signs
     what users install) and the *Upload key certificate* SHA-256.
   - Before the app is on Play, use the upload key only:
     `keytool -list -v -keystore <your upload keystore>` prints it.
   - To try links with a debug build, add this computer's debug key too:
     `keytool -list -v -keystore %USERPROFILE%\.android\debug.keystore -alias androiddebugkey`
     (the store password is `android`). Remove it before launch.
5. **Tell the app.** Add `"WEGOTPETS_LINK_HOST": "getpetloop.com"` to
   `env.json`. Builds made with `--dart-define-from-file=env.json` then share
   links, and the Android build registers the domain itself
   (`android/app/build.gradle.kts`). Install the new build: Android checks
   `assetlinks.json` when the app is installed.
6. **iOS, once there is an Apple licence.** Replace `REPLACE_TEAM_ID` in
   `apple-app-site-association` with the Team ID (developer.apple.com →
   Membership), upload the folder again, and give the App ID the
   **Associated Domains** capability (docs/IOS.md, step 2).
7. **Upload the folder again** whenever a file in it changes.

The AI access consent page (`web_consent/`) needs a host too. It can live on
the same domain under `/oauth/consent/`.

## Checking it

- Open `https://getpetloop.com/.well-known/assetlinks.json` and
  `https://getpetloop.com/.well-known/apple-app-site-association` in a browser: both
  must show the JSON, with no redirect.
- Google's checker:
  `https://digitalassetlinks.googleapis.com/v1/statements:list?source.web.site=https://getpetloop.com&relation=delegate_permission/common.handle_all_urls`
- On an Android phone with the app installed:
  `adb shell pm get-app-links com.limi.pet_companion` should list the
  domain as `verified`. To re-check after fixing the file:
  `adb shell pm verify-app-links --re-verify com.limi.pet_companion`.
- On an iPhone, paste a link into Notes and tap it: WeGotPets should open.
  Apple caches the file through its CDN, so a fix can take a day to show.
- Then share a post from the app to yourself in WhatsApp and tap the link.
  A friend who is signed out lands on the post after signing in.

Links typed into the browser's address bar, or opened from a page on the
same domain, stay in the browser. Both platforms work this way. The
fallback page's **Open in WeGotPets** button covers that case on Android.
