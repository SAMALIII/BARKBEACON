# BARKBEACON
Community Lost Pet Finder &amp; Proximity Radar - Industry Mentored Project

Member 1 - Project Manager & Backend Integration Developer

Member 2 - QA Lead & UI/UX / Frontend Developer

Member 3 - Firebase, Maps & Location Developer

Member 4 - Bluetooth & Sensor Developer


TECHNOLOGIES USED 
- Flutter
- Dart
- Firebase / Cloud Firestore
- Google Maps
- Bluetooth Low Energy (BLE)
- GPS / Location Services
- Smartphone Sensors


## Member 4 - Bluetooth & Proximity Detection (implemented)

* Real BLE scanning, tag detection, RSSI smoothing, Near / Medium / Far classification
* Compass-rotating Pet Radar with a direction sweep and GPS bearing marker
* "Use this phone as a pet tag" mode (second Android phone broadcasts a BarkBeacon tag)
* Bluetooth test-evidence screen (CSV export) and unit tests

See `docs/MEMBER4_BLUETOOTH_GUIDE.md` and `docs/BLUETOOTH_TEST_PLAN.md`.

Run: `flutter pub get` then `flutter run` on two physical Android phones (BLE does not work on emulators).
