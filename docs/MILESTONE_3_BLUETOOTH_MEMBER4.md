# BarkBeacon – Milestone 3 Bluetooth work (Member 4)

## What changed
- Replaced the mock device rows in `lib/screen/bluetooth_scanner_screen.dart` with a real BLE scan using `flutter_blue_plus`.
- Added `lib/services/ble_pet_scanner.dart` as the shared BLE service.
- Rebuilt `lib/screen/radar_screen.dart` to show the selected tag's live RSSI, estimated proximity, last-detected time, and an out-of-range state.
- Added Android BLE permissions in `android/app/src/main/AndroidManifest.xml`.
- Added iOS Bluetooth usage descriptions in `ios/Runner/Info.plist`.
- Added `flutter_blue_plus` and `permission_handler` dependencies to `pubspec.yaml`.

## Important hardware integration step
The app currently identifies a compatible tag by an advertised Bluetooth name beginning with `BarkTag` (case-insensitive). The real beacon must advertise that name, or you must update `isCompatiblePetTag()` in `lib/services/ble_pet_scanner.dart` to match the tag's actual advertised name or agreed service UUID.

A device name is not secure authentication. For a production app, identify the tag using a provisioned unique identifier and preferably a manufacturer/service-data value that is difficult to spoof. Do not treat every nearby Bluetooth device as the lost pet.

## Proximity bands
Current starting thresholds:
- Near: RSSI >= -60 dBm
- Medium: -75 dBm to -61 dBm
- Far: RSSI <= -76 dBm

These are approximate demonstration thresholds. Calibrate them with the actual tag and phone models in open space and indoors. RSSI cannot provide exact metres or direction.

## Out-of-range and return behaviour
The radar remembers the selected tag's Bluetooth remote ID. If that same ID is not observed for more than 10 seconds, it displays `Tag out of range / signal lost`. When the same device is seen again during the scan session, its RSSI and last-detected time update automatically.

This only works while the app is open and scanning. It is not background tracking, and it does not locate a tag that is outside Bluetooth range. If the tag is out of range, the app can only show the last known GPS report/location unless the tag itself has GPS and a network connection.

## Run and test
1. Open the project folder in VS Code or Android Studio.
2. Run `flutter pub get`.
3. Run `flutter doctor` and resolve any Android toolchain issues.
4. Test on a physical Android phone. An emulator cannot reliably test BLE scanning.
5. Turn on Bluetooth and allow the requested permissions.
6. Power on a BLE beacon that advertises a name such as `BarkTag_1234`.
7. Open Bluetooth Scanner, wait for the tag, tap it, then move away and return to test signal changes and out-of-range recovery.

## Files changed
- `pubspec.yaml`
- `android/app/src/main/AndroidManifest.xml`
- `ios/Runner/Info.plist`
- `lib/services/ble_pet_scanner.dart` (new)
- `lib/screen/bluetooth_scanner_screen.dart`
- `lib/screen/radar_screen.dart`

## Not changed
The existing map, Firebase pet-report data model, profile, home screen, and lost-pet reporting flows were left in place. The Map screen's existing GPS last-seen distance is not the same as Bluetooth proximity.
