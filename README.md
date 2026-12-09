
# BARKBEACON
### Community Lost Pet Finder & Proximity Radar
Industry Mentored Project

## Project Overview

BarkBeacon is a community-based lost pet finder application designed to help users locate missing pets using GPS, interactive maps, Bluetooth Low Energy (BLE), and smartphone sensors.

## Team Members and Responsibilities

- **Member 1 - Pethmi:** Project Manager & Backend Integration Developer
- **Member 2 - Nehaara:** QA Lead & UI/UX / Frontend Developer
- **Member 3 - Onela:** Firebase, Maps & Location Developer
- **Member 4 - Ismail:** Bluetooth & Sensor Developer

## Technologies Used

- Flutter
- Dart
- Firebase / Cloud Firestore
- OpenStreetMap
- Flutter Map
- GPS / Location Services
- Geolocator
- Bluetooth Low Energy (BLE)
- Smartphone Sensors

---

## Milestone 1 - Initial Development

Milestone 1 focused on planning the application, identifying system requirements, designing wireframes, and establishing the initial application structure.

### Team Responsibilities

- Pethmi - Team Lead / Project Manager & Backend Integration Developer
- Nehaara - UI/UX & Frontend Developer
- Onela - QA Lead & Firebase
- Ismail - Frontend Developer & Bluetooth and Sensor Research

---

## Milestone 2 - Application Development and Integration

Milestone 2 focuses on developing and integrating the main features of BarkBeacon.

### Main Development Areas

- OpenStreetMap integration using `flutter_map`.
- Retrieving the user's current geographical location.
- GPS functionality using the Geolocator package.
- Lost-pet reporting and location data management.
- Displaying lost-pet locations using map markers.
- Location permission handling.
- Connecting map functionality with Firebase Cloud Firestore.
- Bluetooth Low Energy scanning and proximity detection.
- Smartphone compass and sensor integration.

### Main Objective

To allow users to report lost pets, view their geographical locations, and detect nearby Bluetooth-enabled pet tags through an interactive application.

### Milestone 2 Team Responsibilities

- Pethmi - Project Management, Frontend Development & Backend Integration
- Nehaara - Frontend Development
- Onela - Backend Development, Firebase & Maps Integration
- Ismail - Bluetooth & Sensor Integration, Maps Integration

---

## Member 4 - Bluetooth & Proximity Detection

The Bluetooth module introduces proximity-based pet detection features.

### Implemented Features

- Bluetooth Low Energy (BLE) scanning and tag detection.
- RSSI signal smoothing.
- Near, Medium and Far proximity classification.
- Compass-based Pet Radar with a direction sweep.
- GPS bearing marker.
- Phone-as-a-pet-tag broadcasting mode.
- Bluetooth testing evidence screen with CSV export.
- BLE logic unit tests.

### Testing Requirements

Bluetooth functionality should be tested using two physical Android phones because BLE functionality is not fully supported by Android emulators.

### Testing Instructions

1. Run `flutter pub get`.
2. Connect two physical Android phones.
3. Run the BarkBeacon application on both devices.
4. Test Bluetooth scanning and pet tag broadcasting.

### Documentation

- `docs/MEMBER4_BLUETOOTH_GUIDE.md`
- `docs/BLUETOOTH_TEST_PLAN.md`

---

## Project Goal

The overall goal of BarkBeacon is to provide a simple and effective way for communities to help locate lost pets by combining location tracking, interactive maps, Firebase data management, and Bluetooth proximity detection.
