import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../app_colors.dart';
import '../models/pet.dart';
import '../services/app_prefs.dart';
import '../services/pet_service.dart';
import '../widgets/app_widgets.dart';
import 'map_screen.dart';

/// Create or edit a lost-pet report.
class ReportLostScreen extends StatefulWidget {
  final Map<String, dynamic>? existingReport;

  /// Pre-select this registered pet (used by "Report lost" on a pet card).
  final String? initialPetId;

  const ReportLostScreen({
    super.key,
    this.existingReport,
    this.initialPetId,
  });

  @override
  State<ReportLostScreen> createState() => _ReportLostScreenState();
}

class _ReportLostScreenState extends State<ReportLostScreen> {
  static const int _maxPhotoChars = 700000;

  final PetService _petService = PetService();
  final ImagePicker _picker = ImagePicker();
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _breedController = TextEditingController();
  final _colourController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _ownerNameController = TextEditingController();
  final _ownerEmailController = TextEditingController();
  final _locationController = TextEditingController();
  final _dateController = TextEditingController();

  List<Pet> _pets = [];
  String? _selectedPetId;
  String _reportType = 'registered';

  String? _photoBase64;
  bool _photoChanged = false;

  LatLng? _selectedLocation;
  bool _isLoadingPets = true;
  bool _isSaving = false;
  bool _locationError = false;

  bool get _isEditing => widget.existingReport != null;

  @override
  void initState() {
    super.initState();

    if (_isEditing) {
      _fillFromExistingReport();
    } else {
      _prefillOwner();
    }

    _loadRegisteredPets();
  }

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

  void _fillFromExistingReport() {
    final report = widget.existingReport!;

    _nameController.text = report['petname']?.toString() ?? '';
    _breedController.text = report['breed']?.toString() ?? '';
    _colourController.text = report['colour']?.toString() ?? '';
    _descriptionController.text = report['description']?.toString() ?? '';
    _dateController.text = report['dateLost']?.toString() ?? '';
    _ownerNameController.text = report['ownerName']?.toString() ?? '';
    _ownerEmailController.text = report['ownerEmail']?.toString() ?? '';

    final photo = report['photoBase64']?.toString();
    _photoBase64 = (photo == null || photo.isEmpty) ? null : photo;

    _reportType =
        report['reportCategory']?.toString() == 'unknown' ? 'unknown' : 'registered';

    final latitude = report['latitude'];
    final longitude = report['longitude'];

    if (latitude is num && longitude is num) {
      _selectedLocation = LatLng(latitude.toDouble(), longitude.toDouble());

      _locationController.text =
          '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';
    }

    _selectedPetId = report['registeredPetId']?.toString();
  }

  Future<void> _loadRegisteredPets() async {
    try {
      final maps = await _petService.getPetProfiles();
      final oldProfile = await _petService.getPetProfile();

      if (oldProfile != null &&
          oldProfile['petname'] != null &&
          !maps.any((pet) => pet['id'] == 'my_pet_profile')) {
        maps.insert(0, {'id': 'my_pet_profile', ...oldProfile});
      }

      if (!mounted) return;

      setState(() {
        _pets = maps.map(Pet.fromMap).toList();

        if (!_isEditing && _pets.isNotEmpty) {
          final wanted = widget.initialPetId;
          final match = wanted != null && _pets.any((p) => p.id == wanted);
          _selectedPetId = match ? wanted : _pets.first.id;
          _fillFromSelectedPet();
        }
      });
    } catch (e) {
      debugPrint('Error loading pets: $e');

      if (mounted) {
        showAppSnack(context, 'Could not load registered pets.');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingPets = false);
      }
    }
  }

  Pet? get _selectedPet {
    for (final pet in _pets) {
      if (pet.id == _selectedPetId) return pet;
    }
    return null;
  }

  void _fillFromSelectedPet() {
    final pet = _selectedPet;
    if (pet == null) return;

    _nameController.text = pet.name == 'Unnamed Pet' ? '' : pet.name;
    _breedController.text = pet.breed;
    _descriptionController.text = pet.description;
    _colourController.clear();
    if (pet.ownerName.isNotEmpty) _ownerNameController.text = pet.ownerName;
    if (pet.ownerEmail.isNotEmpty) _ownerEmailController.text = pet.ownerEmail;
    _photoBase64 = pet.photoBase64;
    _photoChanged = false;
  }

  void _clearForUnknownPet() {
    _nameController.clear();
    _breedController.clear();
    _colourController.clear();
    _descriptionController.clear();
    _photoBase64 = null;
    _photoChanged = false;
  }

  // -- photo -----------------------------------------------------------------

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 720,
        maxHeight: 720,
        imageQuality: 72,
      );
      if (file == null) return;
      final encoded = base64Encode(await file.readAsBytes());
      if (encoded.length > _maxPhotoChars) {
        if (mounted) showAppSnack(context, 'That photo is too large. Please choose a smaller one.');
        return;
      }
      if (!mounted) return;
      setState(() {
        _photoBase64 = encoded;
        _photoChanged = true;
      });
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not open the photo. Check app permissions.');
    }
  }

  void _showPhotoOptions() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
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
                    _photoChanged = true;
                  });
                },
              ),
          ],
        ),
      ),
    );
  }

  // -- validation (shared rules in models/pet.dart) ---------------------------

  String? _validatePetName(String? value) =>
      Validators.petName(value, allowEmpty: _reportType == 'unknown');

  Future<void> _selectLastSeenLocation() async {
    final location = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute(
        builder: (_) => const MapScreen(selectLocation: true),
      ),
    );

    if (!mounted || location == null) return;

    setState(() {
      _selectedLocation = location;
      _locationError = false;
      _locationController.text =
          '${location.latitude.toStringAsFixed(6)}, '
          '${location.longitude.toStringAsFixed(6)}';
    });
  }

  DateTime? _parseDate(String value) {
    final parts = value.split('/');
    if (parts.length != 3) return null;

    final day = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final year = int.tryParse(parts[2]);

    if (day == null || month == null || year == null) {
      return null;
    }

    if (year < 2020 || month < 1 || month > 12) {
      return null;
    }

    final date = DateTime(year, month, day);

    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }

    return date;
  }

  Future<void> _selectDate() async {
    DateTime initialDate = DateTime.now();

    final existingDate = _parseDate(_dateController.text.trim());
    if (existingDate != null && !existingDate.isAfter(DateTime.now())) {
      initialDate = existingDate;
    }

    final date = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );

    if (date != null && mounted) {
      setState(() {
        _dateController.text = '${date.day}/${date.month}/${date.year}';
      });
    }
  }

  Future<void> _submitReport() async {
    if (_isSaving) return;

    FocusScope.of(context).unfocus();

    final report = widget.existingReport;
    final reportId = report?['id']?.toString();

    if (_isEditing && (reportId == null || reportId.isEmpty)) {
      _showMessage('Could not find the report to update.');
      return;
    }

    final validForm = _formKey.currentState?.validate() ?? false;

    final dateText = _dateController.text.trim();
    final selectedDate = dateText.isEmpty ? null : _parseDate(dateText);

    final validDate = dateText.isEmpty ||
        (selectedDate != null && !selectedDate.isAfter(DateTime.now()));

    setState(() {
      _locationError = _selectedLocation == null;
    });

    if (!validForm) return;

    if (_selectedLocation == null) {
      _showMessage('Please select the last-seen location on the map.');
      return;
    }

    if (!validDate) {
      _showMessage('Please select a valid date that is not in the future.');
      return;
    }

    setState(() => _isSaving = true);

    try {
      final petName = _nameController.text.trim().isEmpty
          ? 'Unknown Pet'
          : _nameController.text.trim();

      final breed = _breedController.text.trim();
      final colour = _colourController.text.trim();
      final description = _descriptionController.text.trim();
      final ownerName = _ownerNameController.text.trim();
      final ownerEmail = _ownerEmailController.text.trim();

      if (_isEditing) {
        await _petService.updateLostPetReport(
          reportId: reportId!,
          petName: petName,
          breed: breed,
          colour: colour,
          description: description,
          latitude: _selectedLocation!.latitude,
          longitude: _selectedLocation!.longitude,
          dateLost: dateText.isEmpty ? null : dateText,
          ownerName: ownerName,
          ownerEmail: ownerEmail,
          photoBase64: _photoChanged ? _photoBase64 : null,
        );
      } else {
        // Do not create a second active report for the same registered pet.
        String? petId;
        String? tagId;
        if (_reportType == 'registered' && _selectedPetId != null) {
          petId = _selectedPetId;
          final existing = await _petService.getActiveLostReportForPet(petId!);
          if (existing != null) {
            if (mounted) {
              _showMessage(
                '$petName already has an active lost report. Open Find a Pet '
                'to edit it or mark it as found.',
              );
            }
            return;
          }
          final pet = _selectedPet;
          tagId = pet?.tagId ?? await _petService.ensureTagId(petId);
        }

        await _petService.saveLostPetLocation(
          petName: petName,
          breed: breed,
          colour: colour,
          description: description,
          latitude: _selectedLocation!.latitude,
          longitude: _selectedLocation!.longitude,
          registeredPetId: petId,
          reportCategory: _reportType,
          dateLost: dateText.isEmpty ? null : dateText,
          ownerName: ownerName,
          ownerEmail: ownerEmail,
          photoBase64: _photoBase64,
          tagId: tagId,
        );
      }

      await AppPrefs.saveOwner(ownerName, ownerEmail);

      if (!mounted) return;

      showAppSnack(
        context,
        _isEditing
            ? 'Lost pet report updated successfully!'
            : 'Lost pet report saved successfully!',
      );

      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Error saving lost pet report: $e');
      if (mounted) {
        _showMessage(
          _isEditing
              ? 'Could not update the report. Please try again.'
              : 'Could not save the report. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _showMessage(String message) {
    showAppSnack(context, message);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _breedController.dispose();
    _colourController.dispose();
    _descriptionController.dispose();
    _ownerNameController.dispose();
    _ownerEmailController.dispose();
    _locationController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = BarkPalette.of(context);

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          _isEditing ? 'Edit Lost Pet Report' : 'Report Lost Pet',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                // banner
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: palette.warning.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _isEditing ? Icons.edit_outlined : Icons.campaign_rounded,
                        size: 34,
                        color: palette.warning,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isEditing ? 'Edit Lost Pet Details' : 'Report a Lost Pet',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _isEditing
                                  ? 'Update the information for this lost pet.'
                                  : 'Share the pet details and last-seen location to help the community.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                if (!_isEditing) ...[
                  _sectionTitle('Type of Report'),
                  _dropdownBox(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _reportType,
                        isExpanded: true,
                        borderRadius: BorderRadius.circular(16),
                        items: const [
                          DropdownMenuItem(
                            value: 'registered',
                            child: Text('My Registered Pet'),
                          ),
                          DropdownMenuItem(
                            value: 'unknown',
                            child: Text('Unknown / Unregistered Pet'),
                          ),
                        ],
                        onChanged: _isSaving
                            ? null
                            : (value) {
                                if (value == null) return;

                                // Reset validation state FIRST, then fill the
                                // fields. (Resetting afterwards used to wipe the
                                // freshly filled values.)
                                _formKey.currentState?.reset();
                                setState(() {
                                  _reportType = value;
                                  if (value == 'registered') {
                                    _fillFromSelectedPet();
                                  } else {
                                    _clearForUnknownPet();
                                  }
                                });
                              },
                      ),
                    ),
                  ),
                  if (_reportType == 'registered') ...[
                    const SizedBox(height: 16),
                    _sectionTitle('Select Registered Pet'),
                    _dropdownBox(
                      child: _isLoadingPets
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          : _pets.isEmpty
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 14),
                                  child: Text(
                                    'No registered pets found. Register one in your Profile, or report an unknown pet instead.',
                                  ),
                                )
                              : DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: _pets.any((p) => p.id == _selectedPetId)
                                        ? _selectedPetId
                                        : null,
                                    isExpanded: true,
                                    borderRadius: BorderRadius.circular(16),
                                    items: _pets
                                        .map(
                                          (pet) => DropdownMenuItem<String>(
                                            value: pet.id,
                                            child: Text(pet.name),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: _isSaving
                                        ? null
                                        : (value) {
                                            if (value == null) return;
                                            _formKey.currentState?.reset();
                                            setState(() {
                                              _selectedPetId = value;
                                              _fillFromSelectedPet();
                                            });
                                          },
                                  ),
                                ),
                    ),
                  ],
                  const SizedBox(height: 18),
                ],

                // photo
                GestureDetector(
                  onTap: _isSaving ? null : _showPhotoOptions,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      PetAvatar(photoBase64: _photoBase64, size: 100),
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: scheme.primary,
                          child: Icon(Icons.photo_camera, size: 16, color: scheme.onPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Pet photo (helps people recognise it)',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 18),

                _sectionTitle('Pet Name'),
                _textField(
                  controller: _nameController,
                  hint: _reportType == 'unknown' ? 'Pet name (if known)' : 'Pet name',
                  icon: Icons.pets,
                  validator: _validatePetName,
                  maxLength: 30,
                ),
                _sectionTitle('Breed'),
                _textField(
                  controller: _breedController,
                  hint: 'Enter breed or Unknown',
                  icon: Icons.category_outlined,
                  validator: Validators.breed,
                  maxLength: 40,
                ),
                _sectionTitle('Colour'),
                _textField(
                  controller: _colourController,
                  hint: 'Enter colour or Unknown',
                  icon: Icons.palette_outlined,
                  validator: Validators.colour,
                  maxLength: 30,
                ),
                _sectionTitle('Description'),
                _textField(
                  controller: _descriptionController,
                  hint: 'Other details to identify the pet',
                  icon: Icons.description_outlined,
                  maxLines: 3,
                  validator: Validators.description,
                  maxLength: 200,
                ),

                _sectionTitle(
                  _reportType == 'unknown' ? 'Your Name (finder)' : "Owner's Name",
                ),
                _textField(
                  controller: _ownerNameController,
                  hint: 'Name people can contact',
                  icon: Icons.person_outline,
                  validator: Validators.ownerName,
                  maxLength: 40,
                ),
                _sectionTitle(
                  _reportType == 'unknown' ? 'Your Email (finder)' : "Owner's Email",
                ),
                _textField(
                  controller: _ownerEmailController,
                  hint: 'name@example.com',
                  icon: Icons.email_outlined,
                  validator: Validators.email,
                  maxLength: 80,
                  keyboardType: TextInputType.emailAddress,
                ),

                _sectionTitle('Last Seen Location'),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _isSaving ? null : _selectLastSeenLocation,
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Select Location on Map'),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: _locationError ? palette.danger : scheme.outline,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _locationController,
                  readOnly: true,
                  decoration: _inputDecoration(
                    'No location selected',
                    Icons.location_on_outlined,
                  ).copyWith(
                    errorText:
                        _locationError ? 'Please select a location on the map.' : null,
                  ),
                ),

                const SizedBox(height: 18),
                _sectionTitle('Date Lost'),
                TextField(
                  controller: _dateController,
                  readOnly: true,
                  onTap: _isSaving ? null : _selectDate,
                  decoration: _inputDecoration(
                    'Select date (optional)',
                    Icons.calendar_month_outlined,
                  ),
                ),

                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: _isSaving ||
                            (!_isEditing &&
                                (_isLoadingPets ||
                                    (_reportType == 'registered' &&
                                        (_pets.isEmpty || _selectedPetId == null))))
                        ? null
                        : _submitReport,
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.warning,
                      foregroundColor: Colors.white,
                    ),
                    icon: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            _isEditing
                                ? Icons.save_outlined
                                : Icons.warning_amber_rounded,
                          ),
                    label: Text(
                      _isSaving
                          ? 'Saving Report...'
                          : _isEditing
                              ? 'Update Report'
                              : 'Mark as Lost',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dropdownBox({required Widget child}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: child,
    );
  }

  Widget _sectionTitle(String text) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 7, top: 4),
        child: Text(
          text,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
        ),
      ),
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    String? Function(String?)? validator,
    int maxLines = 1,
    int? maxLength,
    TextInputType? keyboardType,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      enabled: !_isSaving,
      decoration: _inputDecoration(hint, icon),
    );
  }

  InputDecoration _inputDecoration(String hint, IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon),
      filled: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
    );
  }
}
