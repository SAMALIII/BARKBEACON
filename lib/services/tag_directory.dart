import '../models/pet.dart';
import 'pet_service.dart';

/// What we know about a Bluetooth tag id after looking it up in Firestore.
class TagInfo {
  const TagInfo({this.pet, this.lostReport});

  final Pet? pet;
  final Map<String, dynamic>? lostReport;

  bool get isKnown => pet != null;
  bool get isLost => lostReport != null;
}

/// Looks up which registered pet a tag belongs to, with a short cache so the
/// scanner does not hit Firestore on every refresh.
class TagDirectory {
  TagDirectory._();
  static final TagDirectory instance = TagDirectory._();

  static const Duration _ttl = Duration(seconds: 60);

  final PetService _service = PetService();
  final Map<String, _Entry> _cache = {};
  final Map<String, Future<TagInfo>> _inFlight = {};

  /// Cached result if we have one (may be slightly stale), else null.
  TagInfo? cached(String tagId) => _cache[tagId]?.info;

  Future<TagInfo> resolve(String tagId, {bool force = false}) {
    final entry = _cache[tagId];
    if (!force && entry != null && DateTime.now().difference(entry.time) < _ttl) {
      return Future.value(entry.info);
    }
    return _inFlight[tagId] ??= _load(tagId).whenComplete(() {
      _inFlight.remove(tagId);
    });
  }

  Future<TagInfo> _load(String tagId) async {
    try {
      final pet = await _service.getPetByTagId(tagId);
      Map<String, dynamic>? report;
      if (pet != null) {
        report = await _service.getActiveLostReportForPet(pet.id);
      }
      final info = TagInfo(pet: pet, lostReport: report);
      _cache[tagId] = _Entry(info, DateTime.now());
      return info;
    } catch (_) {
      // Offline or Firestore error: remember "unknown" briefly, don't crash.
      final info = const TagInfo();
      _cache[tagId] = _Entry(info, DateTime.now());
      return info;
    }
  }

  void clear() => _cache.clear();
}

class _Entry {
  _Entry(this.info, this.time);
  final TagInfo info;
  final DateTime time;
}
