# Landing Screen: UI proof of concept

Client-side, browser-based screening of drop-vertical-jump (DVJ) landings
against the Landing Error Scoring System (LESS). Everything runs on the device;
nothing is uploaded or saved.

> Status: **Phase 1 of 5**. Design tokens, light/dark theme, core components and
> the `/design-system` gallery. Screens and the mock pipeline arrive in later
> phases. Full documentation (pipeline swap point, design decisions) lands in
> Phase 5.

## Run it

Requires Flutter 3.44 or newer (developed on 3.47.7 stable) and Chrome.

```bash
cd app
flutter pub get
flutter run -d chrome          # then open  http://localhost:<port>/#/design-system
```

The gallery has a Light / Dark / Side by side switch in its header.

## Release build (what the privacy audit runs against)

```bash
./tool/build_web.sh            # flutter build web --release --no-web-resources-cdn + strict CSP
```

Always build through this script. A plain `flutter build web` loads the
rendering engine (CanvasKit) from a Google CDN, which breaks the
"nothing leaves the browser" claim. The script also injects a strict
Content-Security-Policy, so the browser itself blocks any third-party request.

## Checks

```bash
flutter analyze
flutter test
node tool/network_audit.mjs    # needs Playwright; serves build/web and fails on any off-origin request
```

The test suite includes source-policy guards that scan `lib/` and `web/`:
no over-claiming vocabulary, no storage APIs, no remote URLs, copy only in
`lib/l10n/strings.dart`, a pure-Dart domain layer, and a single LESS cut-off
constant (`lib/domain/screening_config.dart`).

## Screenshots

`docs/screenshots/{graphite,volt}-{clean,instrument}.png` compare the accent
candidates and the optional "instrument" detail layer, light and dark side by
side, from the release build. Open any combination directly with
`/#/design-system?accent=graphite|volt&details=clean|instrument`.
