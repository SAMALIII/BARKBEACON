import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/pet.dart';
import '../services/app_prefs.dart';
import '../services/pet_service.dart';
import '../widgets/app_widgets.dart';

/// Register a new pet or edit an existing one (photo, pet details and the
/// owner's name + email).
class PetFormScreen extends StatefulWidget {
  const PetFormScreen({super.key, this.pet});

  /// Existing pet to edit (null = register a new pet).
  final Pet? pet;

  @override
  State<PetFormScreen> createState() => _PetFormScreenState();
}

class _PetFormScreenState extends State<PetFormScreen> {
  static const int _maxPhotoChars = 700000; // keeps the document < 1 MB

  final PetService _petService = PetService();
  final ImagePicker _picker = ImagePicker();
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _breedController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _ownerNameController = TextEditingController();
  final _ownerEmailController = TextEditingController();

  String? _photoBase64; // current photo (new or existing)
  bool _photoChanged = false;
  bool _photoRemoved = false;
  bool _consent = false;
  bool _isSaving = false;

  bool get _isEditing => widget.pet != null;

  @override
  void initState() {
    super.initState();
    final pet = widget.pet;
    if (pet != null) {
      _nameController.text = pet.name == 'Unnamed Pet' ? '' : pet.name;
      _breedController.text = pet.breed;
      _descriptionController.text = pet.description;
      _ownerNameController.text = pet.ownerName;
      _ownerEmailController.text = pet.ownerEmail;
      _photoBase64 = pet.photoBase64;
      _consent = true; // already agreed when first registered
    } else {
      _prefillOwner();
    }
  }

  /// Re-use the owner details typed for the previous pet.
  Future<void> _prefillOwner() async {
    final name = await AppPrefs.ownerName();
    final email = await AppPrefs.ownerEmail();
    if (!mounted) return;
    if (_ownerNameController.text.isEmpty && name != null) {
      _ownerNameController.text = name;
    }
    if (_ownerEmailController.text.isEmpty && email != null) {
      _ownerEmailController.text = email;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _breedController.dispose();
    _descriptionController.dispose();
    _ownerNameController.dispose();
    _ownerEmailController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 720,
        maxHeight: 720,
        imageQuality: 72,
      );
      if (file == null) return;

      final bytes = await file.readAsBytes();
      final encoded = base64Encode(bytes);
      if (encoded.length > _maxPhotoChars) {
        if (mounted) {
          showAppSnack(context, 'That photo is too large. Please choose a smaller one.');
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _photoBase64 = encoded;
        _photoChanged = true;
        _photoRemoved = false;
      });
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'Could not open the photo. Check app permissions.');
      }
    }
  }

  void _showPhotoOptions() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Take a photo'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _pickPhoto(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from gallery'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _pickPhoto(ImageSource.gallery);
                },
              ),
              if (_photoBase64 != null)
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Remove photo'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    setState(() {
                      _photoBase64 = null;
                      _photoChanged = false;
                      _photoRemoved = true;
                    });
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _save() async {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();

    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!_consent) {
      showAppSnack(context, 'Please accept the contact-sharing notice to continue.');
      return;
    }

    final name = _nameController.text.trim();
    final breed = _breedController.text.trim();
    final description = _descriptionController.text.trim();
    final ownerName = _ownerNameController.text.trim();
    final ownerEmail = _ownerEmailController.text.trim();

    setState(() => _isSaving = true);

    try {
      final pet = widget.pet;
      if (pet != null && pet.id == 'my_pet_profile') {
        await _petService.savePetProfile(
          petName: name,
          breed: breed,
          description: description,
          ownerName: ownerName,
          ownerEmail: ownerEmail,
          photoBase64: _photoChanged ? _photoBase64 : null,
          removePhoto: _photoRemoved,
        );
      } else if (pet != null) {
        await _petService.updatePetProfile(
          petId: pet.id,
          petName: name,
          breed: breed,
          description: description,
          ownerName: ownerName,
          ownerEmail: ownerEmail,
          photoBase64: _photoChanged ? _photoBase64 : null,
          removePhoto: _photoRemoved,
        );
      } else {
        await _petService.addPetProfile(
          petName: name,
          breed: breed,
          description: description,
          ownerName: ownerName,
          ownerEmail: ownerEmail,
          photoBase64: _photoBase64,
        );
      }

      // Only remember the owner on first registration; the Profile header
      // is edited from the Profile screen so later pets don't overwrite it.
      if ((await AppPrefs.ownerName() ?? '').isEmpty) {
        await AppPrefs.saveOwner(ownerName, ownerEmail);
      }

      if (!mounted) return;
      showAppSnack(context, 'Pet profile saved successfully!');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, 'Unable to save pet: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          _isEditing ? 'Edit Pet' : 'Register a Pet',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                // --- photo ---------------------------------------------------
                GestureDetector(
                  onTap: _isSaving ? null : _showPhotoOptions,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      PetAvatar(photoBase64: _photoBase64, size: 124),
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: CircleAvatar(
                          radius: 19,
                          backgroundColor: scheme.primary,
                          child: Icon(
                            Icons.photo_camera,
                            size: 19,
                            color: scheme.onPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _photoBase64 == null ? 'Add a photo of your pet' : 'Tap to change photo',
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5),
                ),
                const SizedBox(height: 22),

                // --- pet -----------------------------------------------------
                const Align(
                  alignment: Alignment.centerLeft,
                  child: SectionHeader('Pet details'),
                ),
                _field(
                  controller: _nameController,
                  label: 'Pet Name',
                  hint: 'e.g. Milo',
                  icon: Icons.pets,
                  validator: Validators.petName,
                  maxLength: 30,
                  capitalization: TextCapitalization.words,
                ),
                _field(
                  controller: _breedController,
                  label: 'Breed',
                  hint: 'e.g. Golden Retriever',
                  icon: Icons.category_outlined,
                  validator: Validators.breed,
                  maxLength: 40,
                  capitalization: TextCapitalization.words,
                ),
                _field(
                  controller: _descriptionController,
                  label: 'Description',
                  hint: 'e.g. Friendly, 3 years old, white paws',
                  icon: Icons.description_outlined,
                  validator: Validators.description,
                  maxLength: 200,
                  maxLines: 3,
                  capitalization: TextCapitalization.sentences,
                ),

                // --- owner ---------------------------------------------------
                const SizedBox(height: 6),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: SectionHeader('Owner details'),
                ),
                _field(
                  controller: _ownerNameController,
                  label: "Owner's Name",
                  hint: 'e.g. Pethmi Perera',
                  icon: Icons.person_outline,
                  validator: Validators.ownerName,
                  maxLength: 40,
                  capitalization: TextCapitalization.words,
                ),
                _field(
                  controller: _ownerEmailController,
                  label: "Owner's Email",
                  hint: 'e.g. name@example.com',
                  icon: Icons.email_outlined,
                  validator: Validators.email,
                  maxLength: 80,
                  keyboardType: TextInputType.emailAddress,
                ),
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: CheckboxListTile(
                    value: _consent,
                    onChanged: _isSaving
                        ? null
                        : (v) => setState(() => _consent = v ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    title: const Text(
                      'If my pet is reported lost, my name and email may be '
                      'shown to people who find it so they can contact me.',
                      style: TextStyle(fontSize: 12.5, height: 1.35),
                    ),
                  ),
                ),
                const SizedBox(height: 22),

                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: _isSaving ? null : _save,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_circle_outline),
                    label: Text(
                      _isEditing ? 'Save Changes' : 'Save Pet',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    required String? Function(String?) validator,
    int maxLength = 50,
    int maxLines = 1,
    TextCapitalization capitalization = TextCapitalization.none,
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        controller: controller,
        validator: validator,
        maxLength: maxLength,
        maxLines: maxLines,
        enabled: !_isSaving,
        textCapitalization: capitalization,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon),
          filled: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
      ),
    );
  }
}
