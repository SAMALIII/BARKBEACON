# Task mapping – where each member's requirements are implemented

## Member 4 – Ismail · Bluetooth & Proximity Detection
| Task | Implementation |
|---|---|
| 1 Real BLE scanning | `services/ble_service.dart` (flutter_blue_plus, shared scanner) |
| 2 Detect compatible tags/beacons | Service UUID `7e3b0001-…`, tag-ID manufacturer data, name prefix `BarkTag` |
| 3 Retrieve RSSI | `BleDevice.rssi` / `smoothedRssi` |
| 4 Process RSSI → proximity | `core/proximity.dart` (Kalman, path-loss distance, calibration) |
| 5 Near / Medium / Far | `classifyProximity` (with hysteresis) |
| 6 Permissions / Bluetooth off | `services/ble_permissions.dart` + status cards with action buttons |
| 7 Test with physical devices | `docs/TWO_PHONE_TEST_GUIDE.md`, QA sheet TC019–TC031 |
Deliverables: functional BLE scanning ✔ · beacon detection ✔ · RSSI proximity ✔ · testing evidence → fill the guide/QA sheet.

## Member 3 – Onela · GPS, Location & Sensors
| Task | Implementation |
|---|---|
| 1 Map ↔ Radar integration | Map → *Track on Radar* → `AppNav.openRadar(RadarTarget)` |
| 2–3 Compass / heading | `HeadingSensor.kt` + `compass_service.dart` |
| 4 Direction info for Radar | GPS bearing + declination, `core/radar_logic.dart` |
| 5 Permissions / sensor unavailable | Radar notices (no compass, calibration, GPS off/denied) |
| 6 Test accuracy | QA TC032–TC037 |
| 7 Location passed correctly | `RadarTarget.fromReport` (lat/lon, ids, owner, photo) |
Deliverables: compass ✔ · sensor integration ✔ · test results → QA sheet · limitations → `SENSOR_AND_BLE_LIMITATIONS.md` ✔

## Member 2 – Nehaara · UI/UX & Frontend
Scanner UI (status card, pet tiles, bars, trend), Radar UI (`radar_painter.dart`, Searching / Nearby / Out of range),
dark/light theme, consistent components (`widgets/app_widgets.dart`), pet photo + forms, all buttons/navigation wired.
Frontend tests: QA TC038, TC040, TC042, TC045.

## Member 1 – Pethmi · Project Manager & Integration
Integration of Bluetooth + Radar + Map (`main_shell.dart`, `app_nav.dart`), Firestore → Radar target
(`pet_service.dart`, `tag_directory.dart`), navigation Map ↔ Scanner ↔ Radar ↔ Profile,
bug fixes (see `CHANGES_SUMMARY.md`). Suggested Git flow: branch per member → PR → merge into `main`; commit message per feature.
