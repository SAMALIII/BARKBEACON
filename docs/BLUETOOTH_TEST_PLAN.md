# Bluetooth Test Plan & Evidence Template (Member 4)

Devices: Phone A (scanner) = ______________  Android ___ | Phone B (pet tag) = ______________  Android ___
Place: ______________ (indoor / outdoor)  Date: __________

## A. Functional tests

| ID | Test | Steps | Expected | Result | Evidence (screenshot) |
|----|------|-------|----------|--------|-----------------------|
| B1 | Permissions first run | Fresh install, open Scanner | Android asks for Nearby devices + Location | | |
| B2 | Permission denied | Deny the dialog | Banner "Bluetooth permission needed" + *Allow* button | | |
| B3 | Permission blocked | Deny twice / "Don't ask again" | Banner "Permission blocked" + *Settings* button | | |
| B4 | Bluetooth off | Turn Bluetooth off, open Scanner | Banner "Bluetooth is turned off" + *Turn on* works | | |
| B5 | Bluetooth switched off while scanning | Turn off in quick settings | List clears, banner appears, scan resumes automatically when turned on | | |
| B6 | Location off | Turn Location off | Banner "Location is turned off" + *Open* | | |
| B7 | Tag detected | Phone B: Start broadcasting | `BarkTag_1234` + pet name appear on Phone A within ~5 s | | |
| B8 | Other devices ignored | Switch on "Show all Bluetooth devices" | Non-BarkBeacon devices only appear under that switch | | |
| B9 | Tag stops | Phone B: Stop broadcasting | Card shows "signal lost" after ~8 s, disappears after ~20 s | | |
| B10 | Radar compass | Open radar, rotate Phone A 360 degrees | Dial rotates, N stays at real north | | |
| B11 | Direction sweep | Turn slowly on the spot | Coverage reaches 100 %, green line points towards Phone B (+-30 deg) | | |

## B. Signal-strength vs distance (use *Bluetooth Test Evidence* screen)

Measure with a tape. Hold both phones at chest height, same orientation. Capture 5 s at each distance, copy CSV.

| Real distance (m) | Avg RSSI (dBm) | Min / Max | Class shown | Estimated (m) | Class correct? |
|-------------------|----------------|-----------|-------------|---------------|----------------|
| 0.5 | | | | | |
| 1 | | | | | |
| 2 | | | | | |
| 3 | | | | | |
| 5 | | | | | |
| 8 | | | | | |
| 10 | | | | | |

Expected trend: RSSI falls as distance grows; Near at about <= 1.5 m, Medium about 1.5-6 m, Far beyond (indoor values vary - report what you measured and, if needed, adjust the thresholds in `Rssi` and re-run `flutter test`).

## C. Conclusions to write in the report
1. Detection range achieved: ____ m (line of sight) / ____ m (through a wall).
2. Smoothing reduced RSSI jitter from +-__ dB (raw) to +-__ dB (smoothed).
3. Classification accuracy: __ of __ captures matched the true distance band.
4. Limitations observed (body blocking, phone orientation, Android version differences).
