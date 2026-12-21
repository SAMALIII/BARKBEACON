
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
<<<<<<< HEAD
- Google Maps
- Bluetooth Low Energy (BLE)
- GPS / Location Services
- Smartphone Sensors

<MILESTONE 1 (team roles)>

 Pethmi - Team Lead [Project Manager & Backend Integration Developer]
 
 Nehaara -  UI/UX / Frontend Developer 
 
 Onela - QA Lead & Firebase
 
 Ismail - Frontend Developer &  Bluetooth & Sensor Developer [testing stage]

 
 
< MILESTONE 2 >

Milestone 2 focuses on integrating map and location functionality into BarkBeacon.


Main Development Areas

-OpenStreetMap integration using flutter_map.

-Retrieving the user's current geographical location.

-GPS functionality using the Geolocator package.

-Lost-pet reporting and location data management.

-Displaying lost-pet locations using map markers.

-Location permission handling.

-Connecting map functionality with Firebase Cloud Firestore.


Main Objective

To allow users to view geographical locations and identify where lost pets have been reported through an interactive map.

<(team roles)>

Pethmi - PM / Frontend Dev / Backend Integration

Nehaara - Frontend Dev

Onela - Backend Dev / Firebase /Maps Integration

Ismail - Maps Integration / Bluetooth (research stage)


 <MILESTONE 3>

Milestone 3 focuses on implementing Bluetooth-based proximity detection and radar functionality to help users identify nearby lost pets and understand their approximate direction.

Main Development Areas

- Bluetooth Low Energy (BLE) integration for nearby device detection.
  
- Bluetooth scanning and advertising functionality.

  
- Proximity detection between BarkBeacon devices.

  
- Distance estimation using Bluetooth signal information.

  
- Radar interface for displaying nearby pet tags.

  
- Compass and smartphone sensor integration for directional guidance.

  
- Bluetooth permissions and device compatibility handling.

  
- Integration of proximity functionality with the existing application.

Main Objective

To enhance BarkBeacon with proximity-based detection, allowing users to identify nearby pet tags and receive directional guidance through the radar interface.

Team Responsibilities

Pethmi – Project Management, System Integration & Backend Integration

Nehaara – UI/UX, Frontend Development & Quality Assurance

Onela – GPS, Location & Firebase Integration

Ismail – Bluetooth Low Energy, Proximity Detection & Sensor Integration

=======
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
>>>>>>> member1-integration
