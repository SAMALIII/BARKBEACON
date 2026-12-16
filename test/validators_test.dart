import 'dart:math' as math;

import 'package:barkbeacon/models/pet.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Validators', () {
    test('pet name', () {
      expect(Validators.petName('Milo'), isNull);
      expect(Validators.petName("Mr. O'Neil-Jr"), isNull);
      expect(Validators.petName(''), isNotNull); // TC018: empty pet name
      expect(Validators.petName('   '), isNotNull);
      expect(Validators.petName('M'), isNotNull);
      expect(Validators.petName('123'), isNotNull);
      expect(Validators.petName('', allowEmpty: true), isNull);
    });

    test('breed, colour and description', () {
      expect(Validators.breed('Golden Retriever'), isNull);
      expect(Validators.breed('Lab99'), isNotNull);
      expect(Validators.colour('Unknown'), isNull);
      expect(Validators.colour(''), isNotNull);
      expect(Validators.description('Friendly dog'), isNull);
      expect(Validators.description('hi'), isNotNull);
      expect(Validators.description('x' * 201), isNotNull);
    });

    test('owner name and email', () {
      expect(Validators.ownerName('Pethmi Perera'), isNull);
      expect(Validators.ownerName(''), isNotNull);
      expect(Validators.email('name@example.com'), isNull);
      expect(Validators.email('first.last+tag@mail.co.lk'), isNull);
      expect(Validators.email('no-at-sign.com'), isNotNull);
      expect(Validators.email('a@b'), isNotNull);
      expect(Validators.email(''), isNotNull);
    });
  });

  group('generateTagId', () {
    test('is 6 characters from the safe alphabet', () {
      final id = generateTagId(random: math.Random(42));
      expect(id.length, 6);
      expect(RegExp(r'^[A-HJ-NP-Z2-9]{6}$').hasMatch(id), isTrue);
    });

    test('is different each time (very likely)', () {
      final rng = math.Random(1);
      final ids = {for (var i = 0; i < 50; i++) generateTagId(random: rng)};
      expect(ids.length, greaterThan(45));
    });
  });

  group('Pet / RadarTarget', () {
    test('Pet.fromMap copes with missing fields', () {
      final pet = Pet.fromMap({'id': 'abc', 'petname': 'Milo'});
      expect(pet.name, 'Milo');
      expect(pet.ownerEmail, '');
      expect(pet.photoBase64, isNull);
      expect(pet.tagId, isNull);
    });

    test('RadarTarget.fromReport reads coordinates and ids', () {
      final target = RadarTarget.fromReport({
        'petname': 'Bella',
        'latitude': 7.2,
        'longitude': 79.8,
        'registeredPetId': 'p1',
        'tagId': 'K7M2QX',
      });
      expect(target.hasLocation, isTrue);
      expect(target.petId, 'p1');
      expect(target.tagId, 'K7M2QX');
      expect(target.copyWith(tagId: 'ZZZZZZ').tagId, 'ZZZZZZ');
    });
  });
}
