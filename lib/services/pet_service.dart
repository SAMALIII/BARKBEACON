import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/pet.dart';

/// All Firestore access for pets and lost-pet reports.
///
/// Everything lives in the single `pet` collection (as in the original app):
///  * `recordType == 'pet_profile'`  -> registered pets
///  * `reportType == 'lost_pet'`     -> lost-pet reports
///  * document `my_pet_profile`      -> legacy single profile (still supported)
class PetService {
  final CollectionReference<Map<String, dynamic>> petCollection =
      FirebaseFirestore.instance.collection('pet');

  // ---------------------------------------------------------------------------
  // Original test helpers (kept so firestore_test.dart still works)
  // ---------------------------------------------------------------------------

  Future<void> savePet(String petName) async {
    await petCollection.add({
      'petname': petName,
      'description': 'Test pet for Firestore',
      'is lost': true,
      'latitude': 7.2083,
      'longitude': 79.8358,
    });
  }

  Future<List<String>> getPetNames() async {
    final snapshot = await petCollection.get();

    return snapshot.docs
        .where((doc) => doc.data().containsKey('petname'))
        .map((doc) => doc.data()['petname'].toString())
        .toList();
  }

  // ---------------------------------------------------------------------------
  // Pet profiles
  // ---------------------------------------------------------------------------

  /// Registers a pet. A unique 6-character tag id is generated so the pet can
  /// be recognised when a phone/beacon broadcasts it over Bluetooth.
  Future<String> addPetProfile({
    required String petName,
    required String breed,
    required String description,
    String ownerName = '',
    String ownerEmail = '',
    String? photoBase64,
  }) async {
    final document = await petCollection.add({
      'petname': petName,
      'breed': breed,
      'description': description,
      'ownerName': ownerName,
      'ownerEmail': ownerEmail,
      'photoBase64': ?photoBase64,
      'tagId': await _uniqueTagId(),
      'recordType': 'pet_profile',
      'createdAt': FieldValue.serverTimestamp(),
    });

    return document.id;
  }

  Future<void> updatePetProfile({
    required String petId,
    required String petName,
    required String breed,
    required String description,
    String? ownerName,
    String? ownerEmail,
    String? photoBase64,
    bool removePhoto = false,
  }) async {
    await petCollection.doc(petId).update({
      'petname': petName,
      'breed': breed,
      'description': description,
      'ownerName': ?ownerName,
      'ownerEmail': ?ownerEmail,
      'photoBase64': ?photoBase64,
      if (removePhoto) 'photoBase64': FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<List<Map<String, dynamic>>> getPetProfiles() async {
    final snapshot = await petCollection
        .where('recordType', isEqualTo: 'pet_profile')
        .get();

    final pets = snapshot.docs.map((doc) {
      return <String, dynamic>{'id': doc.id, ...doc.data()};
    }).toList();

    // Oldest first so the list order is stable.
    pets.sort((a, b) => _millis(a['createdAt']).compareTo(_millis(b['createdAt'])));
    return pets;
  }

  /// Legacy single-profile document.
  Future<Map<String, dynamic>?> getPetProfile() async {
    final document = await petCollection.doc('my_pet_profile').get();

    if (!document.exists) return null;

    return document.data();
  }

  Future<void> savePetProfile({
    required String petName,
    required String breed,
    required String description,
    String? ownerName,
    String? ownerEmail,
    String? photoBase64,
    bool removePhoto = false,
  }) async {
    // merge: true so editing never wipes fields added later (tagId, photo...).
    await petCollection.doc('my_pet_profile').set({
      'petname': petName,
      'breed': breed,
      'description': description,
      'ownerName': ?ownerName,
      'ownerEmail': ?ownerEmail,
      'photoBase64': ?photoBase64,
      if (removePhoto) 'photoBase64': FieldValue.delete(),
    }, SetOptions(merge: true));
  }

  Future<Pet?> getPetById(String petId) async {
    final doc = await petCollection.doc(petId).get();
    if (!doc.exists) return null;
    return Pet.fromMap({'id': doc.id, ...?doc.data()});
  }

  /// Looks up the pet that owns a Bluetooth tag id.
  Future<Pet?> getPetByTagId(String tagId) async {
    final snapshot = await petCollection
        .where('tagId', isEqualTo: tagId)
        .limit(1)
        .get();
    if (snapshot.docs.isEmpty) return null;
    final doc = snapshot.docs.first;
    return Pet.fromMap({'id': doc.id, ...doc.data()});
  }

  /// Returns the pet's tag id, creating (and saving) one for older pets that
  /// were registered before tags existed.
  Future<String> ensureTagId(String petId) async {
    final doc = await petCollection.doc(petId).get();
    final existing = doc.data()?['tagId']?.toString();
    if (existing != null && existing.isNotEmpty) return existing;

    final tagId = await _uniqueTagId();
    await petCollection.doc(petId).set({'tagId': tagId}, SetOptions(merge: true));
    return tagId;
  }

  Future<void> deletePetProfile(String petId) async {
    await petCollection.doc(petId).delete();
  }


Future<String> _uniqueTagId() async {
  const maxAttempts = 20;

  for (var i = 0; i < maxAttempts; i++) {
    final candidate = generateTagId(length: 6);

    final clash = await petCollection
        .where('tagId', isEqualTo: candidate)
        .limit(1)
        .get();

    if (clash.docs.isEmpty) {
      return candidate;
    }
  }

  throw StateError(
    'Could not generate a unique Bluetooth tag ID. Please try again.',
  );
}


  // ---------------------------------------------------------------------------
  // Lost-pet reports
  // ---------------------------------------------------------------------------

  // Create a new lost-pet report.
  Future<String> saveLostPetLocation({
    required String petName,
    required String description,
    required double latitude,
    required double longitude,
    String breed = 'Unknown',
    String colour = 'Unknown',
    String? registeredPetId,
    String reportCategory = 'registered',
    String? dateLost,
    String ownerName = '',
    String ownerEmail = '',
    String? photoBase64,
    String? tagId,
  }) async {
    final document = await petCollection.add({
      'petname': petName,
      'breed': breed,
      'colour': colour,
      'description': description,
      'latitude': latitude,
      'longitude': longitude,
      'reportType': 'lost_pet',
      'reportCategory': reportCategory,
      'registeredPetId': registeredPetId,
      'dateLost': dateLost,
      'ownerName': ownerName,
      'ownerEmail': ownerEmail,
      'photoBase64': ?photoBase64,
      'tagId': ?tagId,
      'status': 'lost',
      'is lost': true,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    return document.id;
  }

  // Retrieve reports, including older reports without a status.
  // Found reports are excluded from active map markers.
  Future<List<Map<String, dynamic>>> getLostPetLocations() async {
    final snapshot = await petCollection
        .where('reportType', isEqualTo: 'lost_pet')
        .get();

    return snapshot.docs
        .where((doc) {
          final data = doc.data();
          final status = data['status'];

          return status != 'found' && data['is lost'] != false;
        })
        .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
        .toList();
  }

  /// The active lost report of a registered pet, if any.
  Future<Map<String, dynamic>?> getActiveLostReportForPet(String petId) async {
    final snapshot = await petCollection
        .where('reportType', isEqualTo: 'lost_pet')
        .where('registeredPetId', isEqualTo: petId)
        .get();

    for (final doc in snapshot.docs) {
      final data = doc.data();
      if (data['status'] != 'found' && data['is lost'] != false) {
        return <String, dynamic>{'id': doc.id, ...data};
      }
    }
    return null;
  }

  // Edit an existing report without creating a duplicate.
  Future<void> updateLostPetReport({
    required String reportId,
    required String petName,
    required String breed,
    required String colour,
    required String description,
    required double latitude,
    required double longitude,
    String? dateLost,
    String? ownerName,
    String? ownerEmail,
    String? photoBase64,
  }) async {
    await petCollection.doc(reportId).update({
      'petname': petName,
      'breed': breed,
      'colour': colour,
      'description': description,
      'latitude': latitude,
      'longitude': longitude,
      'dateLost': dateLost,
      'ownerName': ?ownerName,
      'ownerEmail': ?ownerEmail,
      'photoBase64': ?photoBase64,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  
  /// Updates the latest known location of an existing lost-pet report.
  Future<void> updateLostPetLocation({
    required String reportId,
    required double latitude,
    required double longitude,
  }) async {
    if (latitude < -90 || latitude > 90) {
      throw ArgumentError('Invalid latitude.');
    }

    if (longitude < -180 || longitude > 180) {
      throw ArgumentError('Invalid longitude.');
    }

    await petCollection.doc(reportId).update({
      'latitude': latitude,
      'longitude': longitude,
      'locationUpdatedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
  // Mark an existing report as found; retain its history in Firebase.
  Future<void> markLostPetAsFound(String reportId) async {
    await petCollection.doc(reportId).update({
      'status': 'found',
      'is lost': false,
      'foundAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }


  static int _millis(dynamic value) {
    if (value == null) return 0;
    if (value is Timestamp) return value.millisecondsSinceEpoch;
    if (value is DateTime) return value.millisecondsSinceEpoch;
    return 0;
  }
}
