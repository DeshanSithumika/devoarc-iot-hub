# Feature status

Verified on 2026-11-30 with Flutter 3.50.1: `flutter analyze` clean · `flutter test` **112 passed** (+5 in devoarc-modules) ·
`flutter build apk --debug` ✓ · `flutter build ios --simulator` ✓ · launches on iOS simulator.
All tests are software-only (fake BLE transport, fake HTTP adapter, in-memory DB).
**Nothing has been tested with physical hardware.**

## Fully implemented (software)
- App shell: onboarding, 5-tab navigation (Home, Devices, Explore, Alerts, Account), GoRouter with validated route params, dark (primary) + light theme, design-system widgets
- Module system: verified catalogue (checksum, optional Ed25519), compatibility (core version, platform, implementation present), states AVAILABLE/DOWNLOADING/INSTALLED/UPDATE_AVAILABLE/DISABLED/INCOMPATIBLE/FAILED, install/update/disable/enable/remove, release-status visibility
- Device registry (Drift): register, de-duplicate re-pairing, rename, remove (module cleanup + secrets wiped), last connected, firmware, battery
- Secure storage for all secrets; safe (redacting, debug-only) logging
- Local notification history (bounded, unread badge, mark read, clear)
- HTTP foundation: Dio client, timeouts, error mapping, response validation, auth interceptor with refresh-token rotation and single-flight refresh, session expiry
- Command validation from manifest definitions (unknown/out-of-range commands never sent)
- **Modules from GitHub** (or any HTTPS host): signed catalogue (Ed25519 per manifest), ETag caching, offline cache re-verified at start, no downgrades, hash-pinned icons, sync status + pull-to-refresh in Explore; publisher tooling + CI in `../devoarc-modules`
- **Design system v2**: Space Grotesk + Inter (bundled), refined dark/light themes, skeletons, staggered motion (reduce-motion aware), haptics, tablet content width; redesigned hub and module screens
- **App icon** (iOS, Android adaptive + monochrome) and native splash, generated from `tool/brand/render_brand.py`

## Implemented but not physically tested
- **OrbitDrive module**: BLE scan/pair (passkey)/reconnect, dashboard sync (GPS speed, time, weather, media, notifications on Android), trip, timer, device settings, Wi-Fi setup, LAN remote (HMAC), diagnostics
- **BodyCam module**: QR pairing + Wi-Fi join (verified against `/api/status` before registering), live MJPEG preview, record start/stop, recordings download/delete/share, settings, BLE hotspot provisioning, share QR, address fallback
- **Declarative modules (module player)**: modules described as data in the catalogue (`runtime` section: BLE transport, state, byte frames, expressions, 13 widget types) run without module code in the app; strict validation with readable errors, `tool/check_module.dart` for authors. **Bionic Butterfly** is the first: byte-identical frames to its firmware (`bf_phone.h`), unit- and widget-tested with a fake butterfly; not yet tested on a phone with the real butterfly
- Merged native code: Android notification listener + media session channels, Android/iOS camera Wi-Fi join

## Partially implemented
- Telemetry: modules show live status; no historical charts yet (no device publishes history)
- Connectivity: offline banner; no sync queue (nothing to sync without a backend)

## Future-ready (contracts exist, needs an external dependency)
- Sign-in / registration / password reset / session revocation → needs DevoArc auth API
- Ownership verification (`Ownership.pending/verified`) → needs device-ownership API
- Remote catalogue on the DevoArc platform → same `RemoteCatalogSource`, just a different `DEVOARC_MODULES_URL`
- Firmware OTA → needs firmware service and a bootloader/OTA protocol on each device (BodyCam/OrbitDrive have none exposed to the app)
- Push notifications (FCM) → needs a Firebase project and backend sender

## Not implemented
- RC car, drone, robot, robotic arm, RC boat, generic IoT modules — no hardware or protocol exists
- MiniCam (needs DevoArc Family backend)
- Marketplace product listing/purchase, orders, warranty, support tickets — need commerce backend
- Integration tests on devices, release signing

## Known limitations
- One OrbitDrive link at a time (as in the original app and firmware)
- Notification/media forwarding is Android-only (iOS restriction)
- Cleartext HTTP is allowed app-wide on Android for local devices (Android cannot scope to private ranges); device traffic is token/HMAC authenticated
- While a BodyCam screen is open on Android, app traffic is bound to the camera Wi-Fi (no internet for other modules during that time)
