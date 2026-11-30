# Audit and plan (2026-11-30)

## 1. What exists in `~/Desktop/iot`

| Project | Phone-facing protocol | Existing app | Hardware status |
|---|---|---|---|
| `DEVOARC-ORBITDRIVE-V1` (round display robot) | BLE GATT v1 (LE Secure Connections, framed JSON) + LAN HTTP with HMAC challenge-response | Flutter, ~4k lines, `flutter_reactive_ble` + `provider`, Android notification/media listener | Firmware host-tested; **not tested on hardware** |
| `DEVOARC-BODYCAM-V1` (ESP32-CAM wearable) | HTTP on camera AP / shared Wi-Fi (token), MJPEG preview, BLE encrypted Wi-Fi provisioning | Flutter, ~2k lines, `universal_ble`, InheritedNotifier | Acceptance checklist not yet run on hardware |
| `devoarc-kids` (MiniCam + MiniPlayer + Family) | MiniCam: ESP-IDF BLE Wi-Fi provisioning, then **cloud only** via a backend | `apps/devoarc-family` empty; `backend/src` empty | Host-tested firmware; no board bought |
| `DevoArc-Bionic-Butterfly` | nRF24L01+ to its own transmitter, **no phone link** | none | Concept; not built |

**Not found:** the "DevoArc IoT Commerce Platform" backend (auth, customers, products, modules,
devices, ownership, telemetry, firmware, orders, support APIs). No API, database schema or
product/module/firmware registry exists anywhere in the workspace.

**No RC car, drone, robot, robotic arm or RC boat hardware or protocol exists.**

## 2. Decisions

1. **New project `devoarc-iot-hub/`**; the two stand-alone apps are left untouched as references.
2. **OrbitDrive and BodyCam are ported as the first two modules**: they are the only products with
   a phone protocol and a working app. Behaviour is preserved; see `STATUS.md` for the small changes.
3. **One BLE stack: `universal_ble`** (BSD-3, actively maintained, MTU/RSSI/pairing on Android+iOS).
   `flutter_blue_plus` 2.x moved to a commercial licence; `flutter_reactive_ble` is stale.
4. **`material_ui`** instead of `package:flutter/material.dart` (deprecated since Flutter 3.47).
5. **Local mode.** With no backend, the app registers devices on the phone (`ownership = local`).
   Auth/marketplace/orders/firmware/push are *not faked*: the HTTP layer (Dio, auth interceptor with
   refresh-token rotation, error mapping) is built and tested, and cloud features turn on when
   `DEVOARC_API_BASE_URL` is set and the real endpoints are wired.
6. **Module catalogue = bundled, checksum-sealed manifests** (`assets/modules/catalog.json`).
   A remote catalogue must be Ed25519-signed (verification implemented; public key via
   `--dart-define`). Manifests only activate precompiled code from `lib/device_modules/registry.dart`.
7. **Release status is honest:** OrbitDrive and BodyCam are `TESTING` (visible in development and
   staging builds, hidden in production) until hardware validation passes. MiniCam and Butterfly are
   `DRAFT` (hidden). RC car / drone / robot / arm / boat / generic IoT have no manifest or module.

## 3. Cross-module issues found while combining

| Issue | Resolution |
|---|---|
| BodyCam binds the **whole process** to the camera AP (no internet) on Android, which would break OrbitDrive weather/LAN and the cloud API | The binding is held only while a BodyCam screen is open and released (`route(false)`) on dispose, removal and deactivate |
| BodyCam stored API token + Wi-Fi password in SharedPreferences | Moved to secure storage (Keychain / Keystore) via the device registry |
| OrbitDrive persisted its device in its own prefs | Hub device registry (Drift) is the source of truth; module prefs are namespaced `orbitdrive.` / `bodycam.<id>.` |
| OrbitDrive command list in the protocol doc lagged the firmware (`TIMER_START`, `TIMER_CANCEL`, `SHOW_SCREEN` 0–6) | Manifest built from `orbit_protocol.cpp`; a test pins the ranges |
| Concurrent 401s refreshed twice with an already-rotated refresh token (would log users out) | Fixed in `AuthInterceptor`; covered by a test |

## 4. Phases

| Phase | State |
|---|---|
| 1 Audit + foundation | **Done** |
| 2 Auth + dashboard | Dashboard done; auth blocked on backend |
| 3 Marketplace + module registry | Module registry done (bundled); product/purchase API blocked on backend |
| 4 Discovery + pairing | Done for OrbitDrive (BLE) and BodyCam (QR + Wi-Fi, BLE provisioning) |
| 5 Device engine | Contracts, command validation, BLE transport abstraction done; generic adapters only as real products need them |
| 6 RC car module | **Blocked: no RC car hardware/protocol** |
| 7 Other modules | Blocked on hardware (MiniCam also on backend) |
| 8 Firmware OTA + push | Blocked on firmware service / FCM project; local event history done |
| 9 Account + commerce | Blocked on backend |
| 10 Release | Builds verified; physical testing, signing, icons pending |
