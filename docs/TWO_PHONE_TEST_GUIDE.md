# Two-Phone Bluetooth Test Guide (Phone A = scanner, Phone B = pet tag)

Both phones: Android, Bluetooth ON, BarkBeacon installed (`flutter run` or the APK).
Phone B must support BLE advertising (almost all phones since 2016).

## Setup
1. **Phone B**: Profile → register a pet (photo, owner name/email) → on the pet card tap **Tag mode** → **Start broadcasting**. Keep the screen on and the app open.
   *No pet needed? choose "Custom tag" and type your own tag name.*
2. **Phone A**: open the **Scanner** tab → allow *Nearby devices* and *Location*.
3. A card `BarkTag XXXXXX` (or the pet's name/photo) appears within ~10 s.

## Test procedure (take a screenshot / short video at each ✔ for evidence)
| # | Action | Expected | ✔ Evidence |
|---|---|---|---|
| 1 | Phone A at 1 m | Label **Near**, about -55…-70 dBm | |
| 2 | Move to ~5 m | **Medium**, dBm lower, bars drop | |
| 3 | Move to ~10 m / other room | **Far** or **Out of range** | |
| 4 | Walk toward B | "Getting warmer" | |
| 5 | Walk away | "Getting colder" | |
| 6 | Tap the tag → Radar | Radar opens, status **Nearby** | |
| 7 | Rotate Phone A slowly 360° | Ring rotates like a compass; wedge/direction appears toward Phone B | |
| 8 | Stop broadcasting on B | After ~8 s **Out of range** | |
| 9 | Turn Bluetooth off on A | "Bluetooth is turned off" card + button | |
| 10 | Deny permission | Explanation + "Try again / Open app settings" | |

**Calibrate (recommended before measuring):** hold the phones exactly 1 m apart →
Scanner → tune icon → *Calibrate at 1 m*.

## No second phone / emulator
Scanner → tune icon → **Simulated tag** → drag the Cold↔Hot slider. This exercises the same scanner
and radar code paths (covers test cases TC011/TC012).

## Record results
Fill the `Actual Result` / `Status` columns for TC019–TC047 in `Barkbeacon_QA_updated.xlsx`
and log any defect in the *Bug log* sheet. (The new rows were added with status **Not Tested**
on purpose – only real test runs should change them.)

## If Phone A does not see Phone B
* Phone B must still be on the Tag Mode screen with "Broadcasting" showing.
* Turn **Location** on (Android requires it for BLE scanning on many versions).
* Phone B error "too many advertisers": close other BLE apps (e.g. nRF Connect) and retry.
* Some low-end phones cannot advertise: the app shows "cannot broadcast BLE advertisements".
