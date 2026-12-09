# DevoArc IoT Hub

One Flutter app for every DevoArc device. Each product is a **module**: install it from Explore,
pair the hardware, control it. Two kinds of module:

- **Declarative modules** (e.g. Bionic Butterfly) are pure data in the `devoarc-modules` catalogue:
  the app's module player builds their pairing, Bluetooth link and control screen from the manifest's
  `runtime` section. **Adding one needs no app change**: publish it and the app can install it.
- **Built-in modules** (**OrbitDrive**, **BodyCam**) need deep integrations (encrypted pairing,
  video, notification access) and ship as code, ported from their stand-alone apps.

Start with [`docs/AUDIT_AND_PLAN.md`](docs/AUDIT_AND_PLAN.md) and [`docs/STATUS.md`](docs/STATUS.md).

## Run

```sh
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # Drift + Freezed
flutter run --dart-define-from-file=config/dev.json          # modules from GitHub, TESTING visible
flutter run                                                  # bundled modules only
```

Configuration (`config/*.json` via `--dart-define-from-file`, or individual `--dart-define`s):

| Key | Default | Purpose |
|---|---|---|
| `DEVOARC_ENV` | `development` | `production` hides TESTING modules |
| `DEVOARC_API_BASE_URL` | empty | DevoArc platform API; empty = local mode |
| `DEVOARC_CORE_VERSION` | `1.0.0` | compared with manifests' `minimumCoreVersion` |
| `DEVOARC_MODULES_URL` | empty | HTTPS URL of the signed module catalogue (GitHub raw file, Release asset, or platform API) |
| `DEVOARC_MANIFEST_PUBKEY` | empty | Ed25519 public key (base64) that must have signed every remote manifest |

## Modules from GitHub

Modules are published in the separate **`devoarc-modules`** repository (see its README). The app
merges that signed catalogue with the modules bundled in the build: highest verified version wins,
never a downgrade, unsigned or tampered entries dropped, cached for offline use. Explore shows the sync
state and supports pull-to-refresh. A manifest never contains code: it activates a built-in module, or
describes a declarative module (format: `devoarc-modules/docs/MODULE_FORMAT.md`). Check a declarative
module before publishing with `dart run tool/check_module.dart <manifest.json>`.

## Build

```sh
flutter build apk --release --dart-define-from-file=config/production.json   # Android (minSdk 26, compileSdk 37); add a release signing config first
flutter build ipa                        # iOS; App ID needs the Hotspot Configuration capability
```

## Brand assets

`python3 tool/brand/render_brand.py` → `assets/brand/` (app icon, adaptive foreground, splash) and module
icons in `devoarc-modules`. Then `dart run flutter_launcher_icons` and `dart run flutter_native_splash:create`.
Fonts: Space Grotesk (display) + Inter (text), bundled, OFL.

## Check

```sh
flutter analyze
flutter test
dart run tool/seal_manifests.dart --check   # catalog.json matches catalog.source.json
```

## Layout

```
lib/
  app/            config, theme (tokens + Material 3), router + shell
  core/           api (Dio, auth refresh), auth tokens, storage (Drift, secure store),
                  device contracts + command validation, security (checksum/Ed25519), logging, widgets
  features/       onboarding, dashboard, devices (registry, pairing entry, details), marketplace,
                  modules (manifest, compatibility, catalogue), notifications, account, settings
  device_modules/ registry.dart (built-in modules) + orbitdrive/ + bodycam/
                  declarative/  module player: spec/ (format, expressions, frames), runtime/ (BLE link), ui/
assets/modules/   catalog.source.json (edit) → catalog.json (sealed, bundled)
test/             core, features, widget, device_modules/*
```

## Adding a product module

**Most products: no app change.** Write a declarative module in `devoarc-modules` (see its
`docs/MODULE_FORMAT.md`), check it with `tool/check_module.dart`, sign and push it.

**Only when the declarative format cannot express the product** (or to extend the format itself,
which then serves every later module), write a built-in module:

1. Implement `DeviceModule` in `lib/device_modules/<name>/` (pairing flow returns a `PairedDevice`;
   device home; `watchStatus`; cleanup in `onDeviceRemoved`/`deactivate`). Put secrets only in
   `DeviceRepository.writeSecret`.
2. Register it in `lib/device_modules/registry.dart`.
3. Add its manifest (with every command and range the **firmware** accepts) to
   `assets/modules/catalog.source.json`, run `dart run tool/seal_manifests.dart`.
4. Add native permissions/channels to the Android and iOS projects.
5. Ship `TESTING` until physical hardware validation passes, then `RELEASED`.

A manifest can only activate code that ships in the app; new module code needs an app update.

## Licence

**Proprietary. All rights reserved.** See [LICENSE](LICENSE). No copying, modification, redistribution or commercial use without written permission from DevoArc. Bundled fonts and third-party packages keep their own licences.
