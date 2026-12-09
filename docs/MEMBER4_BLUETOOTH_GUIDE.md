# Member 4 - Bluetooth & Proximity Detection (Ismail)

Everything in this guide maps to the task list and deliverables of Member 4.

## 1. Two-phone test setup (no hardware tag needed)

| Phone | Role | What to open |
|-------|------|--------------|
| **Phone B** (any Android with BLE advertising) | the **pet tag** | Scanner -> *Use this phone as a pet tag* -> enter pet name + tag ID -> **Start broadcasting** (keep screen on) |
| **Phone A** | the **owner / finder** | Scanner -> tag appears as `BarkTag_1234` -> tap it -> **Pet Radar** |

Why this is a valid test: Phone B transmits a real BLE advertisement that contains a BarkBeacon service UUID
(`bd5b0000-0b4e-4bea-a0c0-00000000<TAGID>`). Phone A recognises the tag **only** from that advertisement,
exactly as it would with a hardware tag that broadcasts the same UUID.

## 2. How each requirement is implemented

| # | Requirement | Where | How |
|---|-------------|-------|-----|
| 1 | Actual BLE scanning | `lib/services/ble_service.dart` | `flutter_blue_plus`, low-latency scan, continuous RSSI updates |
| 2 | Detect compatible tags | `ble_models.dart` (`BarkTagProtocol`) | tag = advertisement containing the BarkBeacon UUID; pet name is read from the scan response |
| 3 | Retrieve RSSI | `ble_service.dart` | `ScanResult.rssi` for every advertisement |
| 4 | Process RSSI -> proximity | `ble_models.dart` (`BeaconSighting`, `Rssi`) | median of last 5 readings -> exponential moving average -> log-distance path-loss estimate |
| 5 | Near / Medium / Far | `Rssi.classify...` | Near >= -62 dBm, Medium -62..-78 dBm, Far < -78 dBm, with 2 dB hysteresis so the label does not flicker |
| 6 | Permissions & Bluetooth off | `BleService.checkReadiness` + banners in Scanner/Radar | handles: unsupported, Bluetooth off (with *Turn on* button), permission denied, permanently denied (*Settings* button), location off |
| 7 | Test with physical devices | `ble_test_screen.dart` + `docs/BLUETOOTH_TEST_PLAN.md` | capture 5-second RSSI samples at measured distances, export CSV |

### Radar (compass behaviour)
* `flutter_compass` gives the live heading; the dial is drawn rotated by `-heading`, so **N always points to real north**
  and the phone's forward direction is always the top of the screen. Turn the phone and the dial turns.
* Distance (ring) comes from RSSI. Rings are placed exactly on the Near/Medium thresholds.
* **Direction**: Bluetooth has no direction by itself. The radar uses a *turn-slowly sweep*: it stores the signal
  strength for each of 36 compass sectors and the strongest sector becomes the pet's bearing (green line + blip).
  Green/blue arcs on the rim show the swept sectors. Use the reset button (top right) to restart a sweep.
* If the pet also has a GPS location (opened from the Map), an **amber triangle** on the rim shows the GPS bearing,
  and the GPS distance is shown beside the Bluetooth distance.
* Extras: "Getting closer / Moving away" trend, haptic buzz when Near/Medium/Far changes, calibration button
  (stand 1 m from the tag, press the tune icon).

## 3. Files added / changed

New: `lib/services/ble_models.dart`, `ble_service.dart`, `ble_advertiser.dart`, `compass_service.dart`,
`direction_finder.dart`, `lib/screen/pet_tag_screen.dart`, `ble_test_screen.dart`, `test/ble_logic_test.dart`, `docs/*`.

Rewritten (same class names and constructors, so Home/Map/Profile are untouched):
`lib/screen/bluetooth_scanner_screen.dart`, `lib/screen/radar_screen.dart` (new optional parameter `tagId`).

Config: `pubspec.yaml` (3 packages), `AndroidManifest.xml` (Bluetooth permissions), `MainActivity.kt` (native BLE advertiser),
`ios/Runner/Info.plist` (usage texts).

## 4. Honest limitations (say these in the viva - it shows understanding)
* BLE scanning needs a **compatible broadcasting tag**. A phone cannot recognise a lost pet from random nearby devices.
* RSSI is noisy; walls, bodies, pockets and phone models change it. Distance is an *estimate*; the 3 classes are the reliable output.
* Direction comes from the sweep, not from Bluetooth itself. It is a guide ("warmer/colder"), not GPS-accurate.
* Android BLE advertising address changes about every 15 minutes (privacy). That is why the tag ID is inside the UUID rather than the MAC.
* Some budget phones cannot advertise (`isMultipleAdvertisementSupported = false`); the app detects this and says so.
