
# BARKBEACON
## Community Lost Pet Finder & Proximity Radar – Industry Mentored Project

BarkBeacon is a community-based lost pet finder application that helps users report, locate and track lost pets using GPS, maps and Bluetooth proximity detection.

## Team Members

| Member | Name | Role |
|---|---|---|
| Member 1 | Pethmi | Project Manager & Backend / System Integration |
| Member 2 | Nehaara | UI/UX & Frontend |
| Member 3 | Onela | GPS, Location & Sensor Integration |
| Member 4 | Ismail | Bluetooth & Proximity Detection |

## Technologies Used

- Flutter
- Dart
- Firebase / Cloud Firestore
- OpenStreetMap (`flutter_map`)
- Bluetooth Low Energy (`flutter_blue_plus`)
- Native Android Bluetooth advertising
- GPS / Location Services (`geolocator`)
- Smartphone Compass Sensors
- Shared Preferences

## Features

- Pet registration with profile photos and owner details.
- Lost pet reporting.
- Editing and resolving lost pet reports.
- Map displaying reported lost pets.
- GPS-based location tracking.
- Bluetooth scanner with Near / Medium / Far proximity indications.
- Rotating compass radar.
- Phone-as-pet-tag mode.
- Light and Dark theme support.

## How to Run

Install dependencies:

```bash
flutter pub get
```

Run the application:

```bash
flutter run
```

A physical Android phone is recommended for Bluetooth and compass functionality.

Run tests:

```bash
flutter test
```

## Milestone 3 – Bluetooth & Sensor Integration

Member 4's Bluetooth and sensor implementation includes BLE scanning, proximity detection and radar-related functionality.

Refer to the documentation in the `docs/` folder for implementation details, hardware requirements and testing instructions.

## Documentation

The `docs/` folder contains:

- `CHANGES_SUMMARY.md` – Summary of project changes.
- `MEMBER_TASK_MAPPING.md` – Team responsibilities.
- `SENSOR_AND_BLE_LIMITATIONS.md` – Known sensor and Bluetooth limitations.
- `TWO_PHONE_TEST_GUIDE.md` – Physical device testing guide.
