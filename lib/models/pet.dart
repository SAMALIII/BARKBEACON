import 'dart:math' as math;

/// A registered pet profile (document in the `pet` collection with
/// `recordType == 'pet_profile'`, or the legacy `my_pet_profile` document).
class Pet {
  const Pet({
    required this.id,
    required this.name,
    this.breed = '',
    this.description = '',
    this.ownerName = '',
    this.ownerEmail = '',
    this.photoBase64,
    this.tagId,
  });

  final String id;
  final String name;
  final String breed;
  final String description;
  final String ownerName;
  final String ownerEmail;
  final String? photoBase64;
  final String? tagId;

  factory Pet.fromMap(Map<String, dynamic> map) {
    String text(dynamic v) => v?.toString() ?? '';
    final photo = map['photoBase64']?.toString();
    final tag = map['tagId']?.toString();
    return Pet(
      id: text(map['id']),
      name: text(map['petname']).isEmpty ? 'Unnamed Pet' : text(map['petname']),
      breed: text(map['breed']),
      description: text(map['description']),
      ownerName: text(map['ownerName']),
      ownerEmail: text(map['ownerEmail']),
      photoBase64: (photo == null || photo.isEmpty) ? null : photo,
      tagId: (tag == null || tag.isEmpty) ? null : tag,
    );
  }

  /// Raw map in the same shape the screens used before (keeps old code working).
  Map<String, dynamic> toMap() => {
        'id': id,
        'petname': name,
        'breed': breed,
        'description': description,
        'ownerName': ownerName,
        'ownerEmail': ownerEmail,
        'photoBase64': photoBase64,
        'tagId': tagId,
      };
}

/// Where the Radar should point.
class RadarTarget {
  const RadarTarget({
    required this.petName,
    this.petId,
    this.tagId,
    this.latitude,
    this.longitude,
    this.photoBase64,
    this.ownerName,
    this.ownerEmail,
    this.breed,
  });

  final String petName;
  final String? petId;
  final String? tagId;
  final double? latitude;
  final double? longitude;
  final String? photoBase64;
  final String? ownerName;
  final String? ownerEmail;
  final String? breed;

  bool get hasLocation => latitude != null && longitude != null;

  RadarTarget copyWith({String? tagId, String? photoBase64}) => RadarTarget(
        petName: petName,
        petId: petId,
        tagId: tagId ?? this.tagId,
        latitude: latitude,
        longitude: longitude,
        photoBase64: photoBase64 ?? this.photoBase64,
        ownerName: ownerName,
        ownerEmail: ownerEmail,
        breed: breed,
      );

  /// Build a target from a lost-pet report map (Firestore document).
  factory RadarTarget.fromReport(Map<String, dynamic> report) {
    double? number(dynamic v) => v is num ? v.toDouble() : null;
    String? text(dynamic v) {
      final s = v?.toString();
      return (s == null || s.isEmpty) ? null : s;
    }

    return RadarTarget(
      petName: text(report['petname']) ?? 'Lost Pet',
      petId: text(report['registeredPetId']),
      tagId: text(report['tagId']),
      latitude: number(report['latitude']),
      longitude: number(report['longitude']),
      photoBase64: text(report['photoBase64']),
      ownerName: text(report['ownerName']),
      ownerEmail: text(report['ownerEmail']),
      breed: text(report['breed']),
    );
  }

  factory RadarTarget.fromPet(Pet pet) => RadarTarget(
        petName: pet.name,
        petId: pet.id,
        tagId: pet.tagId,
        photoBase64: pet.photoBase64,
        ownerName: pet.ownerName.isEmpty ? null : pet.ownerName,
        ownerEmail: pet.ownerEmail.isEmpty ? null : pet.ownerEmail,
        breed: pet.breed.isEmpty ? null : pet.breed,
      );
}

/// Input validation shared by the forms (and covered by unit tests).
class Validators {
  Validators._();

  static final RegExp _nameChars = RegExp(r"^[a-zA-Z][a-zA-Z .'-]*$");
  static final RegExp _email =
      RegExp(r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(\.[A-Za-z0-9\-]+)+$');

  static String? petName(String? value, {bool allowEmpty = false}) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) {
      return allowEmpty ? null : 'Please enter your pet name.';
    }
    if (name.length < 2 || name.length > 30) {
      return 'Name must be 2–30 characters.';
    }
    if (!_nameChars.hasMatch(name)) {
      return 'Use letters and common name characters only.';
    }
    return null;
  }

  static String? breed(String? value) {
    final breed = value?.trim() ?? '';
    if (breed.isEmpty) return 'Please enter the pet breed.';
    if (breed.length < 2 || breed.length > 40) {
      return 'Breed must be 2–40 characters.';
    }
    if (!_nameChars.hasMatch(breed)) return 'Breed must contain letters only.';
    return null;
  }

  static String? description(String? value) {
    final description = value?.trim() ?? '';
    if (description.isEmpty) return 'Please enter a description.';
    if (description.length < 5 || description.length > 200) {
      return 'Description must be 5–200 characters.';
    }
    return null;
  }

  static String? colour(String? value) {
    final colour = value?.trim() ?? '';
    if (colour.isEmpty) return 'Enter the colour or type Unknown.';
    if (colour.length < 2 || colour.length > 30) {
      return 'Colour must be 2–30 characters.';
    }
    return null;
  }

  static String? ownerName(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return "Please enter the owner's name.";
    if (name.length < 2 || name.length > 40) {
      return 'Name must be 2–40 characters.';
    }
    if (!_nameChars.hasMatch(name)) {
      return 'Use letters and common name characters only.';
    }
    return null;
  }

  static String? email(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Please enter an email address.';
    if (email.length > 80 || !_email.hasMatch(email)) {
      return 'Enter a valid email address.';
    }
    return null;
  }
}

/// Generates 6-character tag ids such as `K7M2QX`.
String generateTagId({math.Random? random, int length = 6, String? alphabet}) {
  const defaultAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final chars = alphabet ?? defaultAlphabet;
  final rng = random ?? math.Random.secure();
  return List.generate(length, (_) => chars[rng.nextInt(chars.length)]).join();
}
