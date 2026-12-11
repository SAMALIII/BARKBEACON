import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../core/constants.dart';
import '../models/pet.dart';
import '../services/app_prefs.dart';
import '../services/ble_permissions.dart';
import '../services/pet_service.dart';
import '../services/tag_broadcaster.dart';
import '../widgets/app_widgets.dart';

/// Turn THIS phone into a BarkBeacon pet tag. A second phone running the
/// Scanner / Radar will detect it, read the tag id and show the pet.
class TagModeScreen extends StatefulWidget {
  const TagModeScreen({super.key, this.initialPet});

  final Pet? initialPet;

  @override
  State<TagModeScreen> createState() => _TagModeScreenState();
}

class _TagModeScreenState extends State<TagModeScreen> {
  static const String _quickTestValue = '__quick_test__';

  final PetService _petService = PetService();
  final TagBroadcaster _broadcaster = TagBroadcaster.instance;

  List<Pet> _pets = [];
  bool _loadingPets = true;
  String _selected = _quickTestValue; // pet id or quick-test
  String? _activeTagId;
  String? _activeLabel;
  bool _starting = false;
  String? _error;
  BleReadiness? _readinessProblem;

  // A random id for the "quick test tag" that lasts for this screen session.
  late final String _quickTagId = generateTagId();

  // Name typed by the user for a custom tag (no automatic naming).
  final TextEditingController _nameController = TextEditingController();
  String? _nameError;

  @override
  void initState() {
    super.initState();
    if (widget.initialPet != null) _selected = widget.initialPet!.id;
    _loadPets();
    AppPrefs.getString('tag_name').then((value) {
      if (mounted && value != null && _nameController.text.isEmpty) {
        _nameController.text = value;
      }
    });
  }

  Future<void> _loadPets() async {
    try {
      final maps = await _petService.getPetProfiles();
      final legacy = await _petService.getPetProfile();
      if (legacy != null &&
          legacy['petname'] != null &&
          !maps.any((p) => p['id'] == 'my_pet_profile')) {
        maps.insert(0, {'id': 'my_pet_profile', ...legacy});
      }
      if (!mounted) return;
      setState(() {
        _pets = maps.map(Pet.fromMap).toList();
        if (_selected != _quickTestValue &&
            !_pets.any((p) => p.id == _selected)) {
          _selected = _quickTestValue;
        }
      });
    } catch (_) {
      // Offline: quick test tag still works.
    } finally {
      if (mounted) setState(() => _loadingPets = false);
    }
  }

  Future<void> _start() async {
    if (_starting) return;
    setState(() {
      _starting = true;
      _error = null;
      _readinessProblem = null;
    });

    try {
      String tagId;
      String label;

      if (_selected == _quickTestValue) {
        final typed = _nameController.text.trim();
        if (typed.length < 2 || typed.length > 20) {
          setState(() {
            _nameError = 'Enter a name for this tag (2–20 characters).';
            _starting = false;
          });
          return;
        }
        await AppPrefs.setString('tag_name', typed);
        tagId = _quickTagId;
        label = typed;
      } else {
        final pet = _pets.firstWhere((p) => p.id == _selected);
        tagId = pet.tagId ?? await _petService.ensureTagId(pet.id);
        label = pet.name;
      }

      final result = await _broadcaster.start(tagId, name: label);
      if (!mounted) return;

      if (result.success) {
        setState(() {
          _activeTagId = tagId;
          _activeLabel = label;
        });
      } else {
        setState(() {
          _error = result.message;
          _readinessProblem = result.readiness;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not start the tag. Check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _stop() async {
    await _broadcaster.stop();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    // Never leave a phone silently broadcasting after the screen is gone.
    _broadcaster.stop();
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = BarkPalette.of(context);

    return ValueListenableBuilder<bool>(
      valueListenable: _broadcaster.advertising,
      builder: (context, broadcasting, _) {
        return PopScope(
          canPop: !broadcasting,
          onPopInvokedWithResult: (didPop, result) async {
            if (didPop) return;
            final leave = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('Stop broadcasting?'),
                content: const Text(
                  'Leaving this screen turns the pet tag off, so scanners '
                  'will no longer find it.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('Stay'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('Stop and leave'),
                  ),
                ],
              ),
            );
            if (leave == true) {
              await _stop();
              if (context.mounted) Navigator.pop(context);
            }
          },
          child: Scaffold(
            appBar: AppBar(
              centerTitle: true,
              title: const Text(
                'Pet Tag Mode',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Center(
                    child: PulseRings(
                      active: broadcasting,
                      color: palette.success,
                      size: 190,
                      child: Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: broadcasting
                              ? palette.success
                              : scheme.surfaceContainerHighest,
                        ),
                        child: Icon(
                          broadcasting ? Icons.sensors : Icons.sensors_off,
                          size: 48,
                          color: broadcasting
                              ? Colors.white
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Text(
                      broadcasting ? 'Broadcasting as a pet tag' : 'Tag is off',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Center(
                    child: Text(
                      broadcasting
                          ? '${_activeLabel ?? 'Tag'} • ID ${_activeTagId ?? ''}'
                          : 'Use this phone as the pet\'s Bluetooth tag.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
                  const SizedBox(height: 22),

                  if (!broadcasting) ...[
                    const SectionHeader('Which pet is this tag for?'),
                    if (_loadingPets)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else ...[
                      _option(
                        value: _quickTestValue,
                        title: 'Custom tag',
                        subtitle: 'No pet needed — you choose the name',
                        leading: const CircleAvatar(
                          child: Icon(Icons.science_outlined),
                        ),
                      ),
                      ..._pets.map(
                        (pet) => _option(
                          value: pet.id,
                          title: pet.name,
                          subtitle: pet.tagId == null
                              ? 'A tag ID will be created'
                              : 'Tag ID ${pet.tagId}',
                          leading: PetAvatar(photoBase64: pet.photoBase64, size: 40),
                        ),
                      ),
                    ],
                    if (_selected == _quickTestValue) ...[
                      const SizedBox(height: 4),
                      TextField(
                        controller: _nameController,
                        maxLength: 20,
                        textCapitalization: TextCapitalization.words,
                        onChanged: (_) {
                          if (_nameError != null) setState(() => _nameError = null);
                        },
                        decoration: InputDecoration(
                          labelText: 'Tag name',
                          hintText: 'e.g. Milo\'s collar',
                          prefixIcon: const Icon(Icons.label_outline),
                          errorText: _nameError,
                          filled: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                  ],

                  if (_error != null)
                    AppCard(
                      margin: const EdgeInsets.only(bottom: 14),
                      borderColor: palette.danger,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.error_outline, color: palette.danger),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                          if (_readinessProblem == BleReadiness.permissionBlocked)
                            TextButton(
                              onPressed: BlePermissions.openAppSettingsPage,
                              child: const Text('Open app settings'),
                            ),
                        ],
                      ),
                    ),

                  SizedBox(
                    height: 54,
                    child: broadcasting
                        ? FilledButton.icon(
                            onPressed: _stop,
                            style: FilledButton.styleFrom(
                              backgroundColor: palette.danger,
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(Icons.stop_circle_outlined),
                            label: const Text(
                              'Stop broadcasting',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          )
                        : FilledButton.icon(
                            onPressed: _starting ? null : _start,
                            icon: _starting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.play_circle_outline),
                            label: const Text(
                              'Start broadcasting',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                  ),
                  const SizedBox(height: 22),

                  const SectionHeader('How to test with two phones'),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _bullet('Phone A (this one): tap Start broadcasting and keep the app open.'),
                        _bullet('Phone B: open the Scanner tab. The tag appears within a few seconds.'),
                        _bullet('Tap the tag to open the Radar and walk toward Phone A.'),
                        _bullet('Both phones need Bluetooth on. Keep Phone A within about 10 m.'),
                        _bullet('Service UUID: ${BleConstants.serviceUuid}'),
                      ],
                    ),
                  ),
                  if (!_broadcaster.isPlatformSupported) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Tag mode is only available on Android phones.',
                      style: TextStyle(color: AppColors.accentAmber),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _option({
    required String value,
    required String title,
    required String subtitle,
    required Widget leading,
  }) {
    final selected = _selected == value;
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      margin: const EdgeInsets.only(bottom: 10),
      borderColor: selected ? scheme.primary : null,
      onTap: () => setState(() => _selected = value),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Icon(
            selected ? Icons.radio_button_checked : Icons.radio_button_off,
            color: selected ? scheme.primary : scheme.outline,
          ),
        ],
      ),
    );
  }

  Widget _bullet(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 6, right: 8),
            child: Icon(Icons.circle, size: 6),
          ),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 12.5, height: 1.4)),
          ),
        ],
      ),
    );
  }
}
