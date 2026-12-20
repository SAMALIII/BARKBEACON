/// Shared constants for the BarkBeacon Bluetooth "pet tag" protocol.
///
/// A BarkBeacon tag is a phone (or any BLE beacon) broadcasting:
///  * the BarkBeacon service UUID below, and
///  * manufacturer data (company id 0xFFFF) = 6 ASCII characters: the tag id
///    that is stored on the pet's record in Firestore.
class BleConstants {
  BleConstants._();

  /// Custom 128-bit service UUID that identifies a BarkBeacon pet tag.
  static const String serviceUuid = '7e3b0001-9b1d-4c3e-9a55-b4a2f1c0d0e1';

  /// 0xFFFF is the Bluetooth SIG "reserved for testing" company id.
  static const int manufacturerId = 0xFFFF;

  /// Manufacturer-data id used (in the scan response) to carry the tag's
  /// custom display name, UTF-8, at most [maxTagNameBytes] bytes.
  static const int nameManufacturerId = 0xFFFE;
  static const int maxTagNameBytes = 20;

  /// Tag ids are 6 characters from an alphabet without look-alike characters.
  static const int tagIdLength = 6;
  static const String tagAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  /// Generic beacons whose advertised name starts with this are also treated
  /// as compatible pet tags.
  static const String namePrefix = 'BarkTag';

  /// RSSI measured at 1 m used when the user has not calibrated yet.
  static const int defaultTxPowerAt1m = -65;

  /// Environmental path-loss exponent (2 = free space, 2.5-3 = indoors).
  static const double pathLossExponent = 2.5;

  /// Distance classes (metres) for Near / Medium / Far.
  static const double nearMaxMeters = 3.0;
  static const double mediumMaxMeters = 8.0;

  /// A tag not heard for this long is "Out of range".
  static const Duration outOfRangeAfter = Duration(seconds: 8);

  /// A tag not heard for this long is removed from the list.
  static const Duration forgetAfter = Duration(seconds: 45);
}
