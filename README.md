# BARKBEACON
Community Lost Pet Finder & Proximity Radar – Industry Mentored Project

| Member | Role |
|---|---|
| Member 1 – Pethmi | Project Manager & Backend / System Integration |
| Member 2 – Nehaara | UI/UX & Frontend |
| Member 3 – Onela | GPS, Location & Sensor Integration |
| Member 4 – Ismail | Bluetooth & Proximity Detection |

## Technologies
Flutter · Dart · Firebase / Cloud Firestore · OpenStreetMap (flutter_map) · Bluetooth Low Energy (flutter_blue_plus + native Android advertiser) · GPS (geolocator) · Compass (native rotation-vector sensor)

## Run
```bash
flutter pub get
flutter run            # physical Android phone recommended (BLE + compass)
flutter test           # unit tests for proximity, radar logic, validation
```
Requires Android 5+ (BLE advertising for Tag Mode). See `docs/` for the two-phone test guide, limitations and change summary.

## Features
Register pets (photo, owner name/email, tag ID) · Report / edit / resolve lost pets on a map · Bluetooth scanner with
Near/Medium/Far · Rotating compass radar (GPS + Bluetooth) · Phone-as-pet-tag mode · Light/Dark mode
