# BarkBeacon – Summary of Changes

Everything that already worked (Firestore pets, lost-pet reports, map markers,
edit / mark-as-found, validation, date picker, select-location map) has been
**kept**. This list shows what was added or fixed and where.

## 1. New features

| Feature | Where |
|---|---|
| **Real BLE scanning** (flutter_blue_plus), tag detection, RSSI smoothing, Near / Medium / Far, hot/cold trend, out-of-range | `lib/services/ble_service.dart`, `lib/core/proximity.dart`, `lib/screen/bluetooth_scanner_screen.dart` |
| **Phone-as-pet-tag** (BLE advertising, Android) so a 2nd phone can be the tag | `android/.../TagAdvertiser.kt`, `lib/services/tag_broadcaster.dart`, `lib/screen/tag_mode_screen.dart` |
| **Rotating compass Radar** (rotation-vector sensor, true-north correction, GPS bearing, BLE direction sweep, status pills, guidance text) | `android/.../HeadingSensor.kt`, `lib/services/compass_service.dart`, `lib/widgets/radar_painter.dart`, `lib/screen/radar_screen.dart`, `lib/core/radar_logic.dart` |
| **Pet photo** (camera/gallery, stored as compressed base64 in Firestore) | `lib/screen/pet_form_screen.dart`, `lib/widgets/app_widgets.dart` (`PetAvatar`) |
| **Owner name + email** at registration (+ consent notice, "Contact owner" button) | `pet_form_screen.dart`, `pet_service.dart`, `map_screen.dart`, `radar_screen.dart` |
| **Tag ID per pet** (6 chars, unique) linking Bluetooth tag → Firestore pet | `pet_service.dart`, `tag_directory.dart`, `models/pet.dart` |
| **Dark / light / auto mode** (remembered) | `lib/theme/*`, `lib/app_colors.dart`, toggle on Home + Profile |
| **One navigation bar** (Home, Map, Scanner, **Radar**, Profile) + Profile quick links to every screen | `lib/screen/main_shell.dart`, `lib/services/app_nav.dart`, `profile_screen.dart` |
| **Redesigned UI** (gradient hero, stats, feature grid, cards, bottom sheets, nearest-first pet strip) | `home_screen.dart`, `profile_screen.dart`, `map_screen.dart`, all screens |
| **Calibration + simulation mode** for distance and emulator/QA testing | Scanner → settings (tune icon) |
| **Calibration of compass** hint, permission/Bluetooth-off/location-off handling with action buttons | `ble_permissions.dart`, scanner + radar screens |
| Pet deletion, duplicate lost-report guard, confirm before "Mark as Found" | `profile_screen.dart`, `report_lost_screen.dart`, `map_screen.dart` |

## 2. Logical errors fixed

1. **Release builds had no internet** – `INTERNET` permission was only in debug/profile manifests. Added to the main manifest.
2. **Report form wiped fields** – switching report type called `form.reset()` *after* filling the fields, which blanked them. Order fixed.
3. **Map controller crash risk** – `MapController.move` could be called before the map was ready. Now deferred to `onMapReady`.
4. **Bottom navigation** pushed a new screen on every tap (stack kept growing) and Profile/Scanner tabs did nothing. Replaced by one shell with proper tab switching and Android back → Home.
5. **Wrong tab highlighted** on the report screen (always "Home"). Report is now a normal pushed page.
6. **Legacy profile overwrite** – `savePetProfile` used `set()` (dropped new fields). Now `merge: true`.
7. **Radar was only a prototype**, the scanner showed hard-coded fake devices. Both are now real.
8. **Default counter widget test** (always failing) replaced by real unit tests (`test/`).
9. **Duplicate active lost reports** for one pet are blocked with a clear message.
10. **Accidental "Mark as Found"** now asks for confirmation.
11. App label "barkbeacon" → "BarkBeacon"; OSM `userAgentPackageName` set to the real application id.
12. Firebase init failure no longer crashes at startup (app still opens).

## 3. Files

**New:** `lib/core/{constants,angle_utils,proximity,radar_logic}.dart`, `lib/models/pet.dart`,
`lib/services/{ble_service,ble_permissions,tag_broadcaster,compass_service,tag_directory,app_prefs,app_nav}.dart`,
`lib/theme/{app_theme,theme_controller}.dart`, `lib/widgets/{app_widgets,radar_painter}.dart`,
`lib/screen/{main_shell,pet_form_screen,tag_mode_screen}.dart`,
`android/.../TagAdvertiser.kt`, `android/.../HeadingSensor.kt`,
`test/{proximity_test,radar_logic_test,validators_test}.dart`, `docs/*`.

**Rewritten (logic preserved):** `lib/main.dart`, `lib/app_colors.dart`, `lib/services/pet_service.dart`,
`lib/screen/{home,profile,map,report_lost,bluetooth_scanner,radar}_screen.dart`.

**Edited:** `pubspec.yaml` (5 packages), `android/app/src/main/AndroidManifest.xml`,
`android/.../MainActivity.kt`, `ios/Runner/Info.plist`, `README.md`.

**Untouched:** `firebase_options.dart`, `firestore_test.dart`, Gradle files, `google-services.json`.

## 4. How Bluetooth recognises a pet (important for your demo)

A phone cannot identify a pet just by seeing "some Bluetooth device". BarkBeacon tags
broadcast (a) a BarkBeacon **service UUID** and (b) the pet's 6-character **tag ID**.
The scanner only treats devices with that UUID (or a name starting `BarkTag`) as pet
tags, then looks the tag ID up in Firestore to show the pet's name, photo and owner.
For your two-phone test, Phone B runs **Tag Mode**; Phone A runs **Scanner / Radar**.
