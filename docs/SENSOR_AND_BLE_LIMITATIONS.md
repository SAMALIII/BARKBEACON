# Sensor & Bluetooth Limitations (documentation deliverable)

## Bluetooth (RSSI)
* RSSI is **noisy** (±5 dB even when still). We smooth it with a 1-D Kalman filter and ignore sudden spikes.
* **Distance is an estimate** from a path-loss model `d = 10^((TX₁ₘ − RSSI)/(10·n))` with n = 2.5.
  Walls, bodies, pockets, phone model and antenna orientation change it by several metres → we show
  *Near / Medium / Far* (with hysteresis) and "≈" distances, and offer 1 m calibration.
* **BLE gives no direction.** The radar estimates direction by remembering where the signal was
  strongest while you turn (24 × 15° bins, 20 s memory). It is experimental, shown with a confidence bar and a "rough guess" warning.
* Usable range is roughly 10–30 m outdoors, less indoors.
* A phone **cannot identify a pet by itself** – it needs a BarkBeacon tag / phone in Tag Mode (service UUID + tag ID).
* Advertising limits: legacy 31-byte packet (we use 28 bytes); Android may rotate the advertiser address,
  so tags are keyed by **tag ID**, not by MAC address.
* Android limits scan start/stop to 5 times / 30 s → we keep one continuous scan shared by Scanner and Radar.
* Scanning is paused when the Scanner/Radar tab is not visible (battery).
* Android 12+ needs *Nearby devices* permission; Android ≤ 11 needs Location permission **and** Location services ON.
* Tag Mode works while the app is running; if Android kills the app, advertising stops.
* iOS: scanning is possible, but Tag Mode (advertising) and the compass bridge are implemented for **Android only**.

## Compass
* Uses the fused **rotation-vector** sensor (falls back to accelerometer + magnetometer).
* Heading is corrected for **magnetic declination** (`GeomagneticField`) so it matches GPS bearings (needs a GPS fix; otherwise magnetic north ≈ true north within a few degrees in Sri Lanka).
* Phone flat or upright both work (axes are remapped when upright).
* Needs calibration near metal/magnets/cars → app shows a figure-8 hint when sensor accuracy is low.
* Phones without a magnetometer and emulators: radar becomes **north-up** and Bluetooth direction estimate is disabled; distance still works.

## GPS
* Accuracy 3–10 m outdoors, worse indoors. Bearing to a *last-seen* location is the place the pet was last seen, not its live position.
* Lost pet locations are chosen by the reporter on the map.

## Data / privacy
* Pet photos are stored as compressed base64 (≤ ~700 KB) inside the Firestore document (no Firebase Storage needed).
* Owner name/email are shown on lost reports and via "Contact owner"; the registration form asks for consent.
* Firestore rules are not part of this project: restrict writes before any public release.
