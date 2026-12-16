import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/pet.dart';
import '../services/app_nav.dart';
import '../services/app_prefs.dart';
import '../services/pet_service.dart';
import '../theme/theme_controller.dart';
import '../widgets/app_widgets.dart';
import '../app_colors.dart';
import 'pet_form_screen.dart';
import 'report_lost_screen.dart';
import 'tag_mode_screen.dart';

/// Profile hub: my pets, quick links to every other screen, and appearance.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.active = true});

  final bool active;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final PetService _petService = PetService();

  List<Pet> _pets = [];
  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadOwner();
    _loadPets();
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _loadPets(showSpinner: false);
  }

  String _myName = '';
  String _myEmail = '';

  Future<void> _loadOwner() async {
    final n = await AppPrefs.ownerName() ?? '';
    final e = await AppPrefs.ownerEmail() ?? '';
    if (mounted) setState(() { _myName = n; _myEmail = e; });
  }

  Future<void> _editOwner() async {
    final nameC = TextEditingController(text: _myName);
    final emailC = TextEditingController(text: _myEmail);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('My profile'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameC,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Your name'),
            ),
            TextField(
              controller: emailC,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    final name = nameC.text.trim();
    final email = emailC.text.trim();
    nameC.dispose();
    emailC.dispose();
    if (ok == true) {
      await AppPrefs.saveOwner(name, email);
      await _loadOwner();
    }
  }

  Future<void> _loadPets({bool showSpinner = true}) async {
    if (showSpinner) setState(() => _isLoading = true);

    try {
      final maps = await _petService.getPetProfiles();
      final oldProfile = await _petService.getPetProfile();

      // Include the original single-profile document if it exists.
      if (oldProfile != null &&
          oldProfile['petname'] != null &&
          !maps.any((pet) => pet['id'] == 'my_pet_profile')) {
        maps.insert(0, {'id': 'my_pet_profile', ...oldProfile});
      }

      if (!mounted) return;
      setState(() {
        _pets = maps.map(Pet.fromMap).toList();
        _loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = 'Could not load pets. Check your connection.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _openForm([Pet? pet]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => PetFormScreen(pet: pet)),
    );
    if (saved == true) await _loadPets(showSpinner: false);
  }

  Future<void> _deletePet(Pet pet) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove ${pet.name}?'),
        content: const Text(
          'This deletes the pet profile and its tag ID. Existing lost '
          'reports are not affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              'Remove',
              style: TextStyle(color: BarkPalette.of(context).danger),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _petService.deletePetProfile(pet.id);
      if (!mounted) return;
      showAppSnack(context, '${pet.name} removed.');
      await _loadPets(showSpinner: false);
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not remove the pet. Try again.');
    }
  }

  Future<void> _reportLost(Pet pet) async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => ReportLostScreen(initialPetId: pet.id)),
    );
  }

  void _openTagMode(Pet pet) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TagModeScreen(initialPet: pet)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ownerName = _myName;

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text(
          'Profile',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadPets(showSpinner: false),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            // --- header card -------------------------------------------------
            GradientHeader(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 30,
                    backgroundColor: Colors.white,
                    child: Icon(Icons.person, size: 34, color: AppColors.secondaryBlue),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ownerName.isEmpty ? 'Pet Owner' : ownerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _myEmail.isNotEmpty
                              ? _myEmail
                              : _pets.isEmpty
                              ? 'No pets registered yet'
                              : '${_pets.length} registered pet${_pets.length == 1 ? '' : 's'}',
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit my profile',
                    onPressed: _editOwner,
                    icon: const Icon(Icons.edit_outlined, color: Colors.white),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // --- quick actions -----------------------------------------------
            const SectionHeader('Quick actions'),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _QuickAction(
                  icon: Icons.home_rounded,
                  label: 'Home',
                  color: const Color(0xFF3B82F6),
                  onTap: () => AppNav.instance.goTo(AppTab.home),
                ),
                _QuickAction(
                  icon: Icons.map_rounded,
                  label: 'Find a Pet',
                  color: const Color(0xFFEF4444),
                  onTap: () => AppNav.instance.goTo(AppTab.map),
                ),
                _QuickAction(
                  icon: Icons.bluetooth_searching,
                  label: 'Scanner',
                  color: const Color(0xFF0EA5E9),
                  onTap: () => AppNav.instance.goTo(AppTab.scanner),
                ),
                _QuickAction(
                  icon: Icons.radar,
                  label: 'Radar',
                  color: const Color(0xFF16A34A),
                  onTap: () => AppNav.instance.openRadar(),
                ),
                _QuickAction(
                  icon: Icons.campaign_rounded,
                  label: 'Report Lost',
                  color: const Color(0xFFF59E0B),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ReportLostScreen()),
                  ),
                ),
                _QuickAction(
                  icon: Icons.sensors,
                  label: 'Tag Mode',
                  color: const Color(0xFFEC4899),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const TagModeScreen()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),

            // --- my pets -----------------------------------------------------
            SectionHeader(
              'My Registered Pets',
              trailing: TextButton.icon(
                onPressed: () => _openForm(),
                icon: const Icon(Icons.add_circle_outline, size: 20),
                label: const Text('Add pet'),
              ),
            ),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 30),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_loadError != null)
              EmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'Offline',
                message: _loadError!,
                actionLabel: 'Try again',
                onAction: _loadPets,
              )
            else if (_pets.isEmpty)
              EmptyState(
                icon: Icons.pets,
                title: 'Register your first pet',
                message: 'Add a photo, your name and email so people can '
                    'contact you if your pet gets lost.',
                actionLabel: 'Register a pet',
                onAction: () => _openForm(),
              )
            else
              ..._pets.map(
                (pet) => _PetCard(
                  pet: pet,
                  onEdit: () => _openForm(pet),
                  onDelete: () => _deletePet(pet),
                  onReportLost: () => _reportLost(pet),
                  onTag: () => _openTagMode(pet),
                ),
              ),
            const SizedBox(height: 18),

            // --- appearance --------------------------------------------------
            const SectionHeader('Appearance'),
            AppCard(
              child: ListenableBuilder(
                listenable: ThemeController.instance,
                builder: (context, _) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Theme',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<ThemeMode>(
                          segments: const [
                            ButtonSegment(
                              value: ThemeMode.system,
                              icon: Icon(Icons.brightness_auto),
                              label: Text('Auto'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              icon: Icon(Icons.light_mode),
                              label: Text('Light'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              icon: Icon(Icons.dark_mode),
                              label: Text('Dark'),
                            ),
                          ],
                          selected: {ThemeController.instance.mode},
                          onSelectionChanged: (selection) =>
                              ThemeController.instance.setMode(selection.first),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 18),

            // --- privacy -----------------------------------------------------
            const SectionHeader('Privacy & limits'),
            AppCard(
              child: Text(
                'Your name and email are only shown on a lost-pet report and '
                'are used for the "Contact owner" button. Bluetooth distance '
                'is an estimate: walls, bodies and phone models change the '
                'signal. A phone cannot recognise a pet by itself — it needs '
                'a BarkBeacon tag (or a phone in Tag Mode) on the pet.',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.45,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final width = (MediaQuery.of(context).size.width - 40 - 20) / 3;

    return SizedBox(
      width: width,
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

class _PetCard extends StatelessWidget {
  const _PetCard({
    required this.pet,
    required this.onEdit,
    required this.onDelete,
    required this.onReportLost,
    required this.onTag,
  });

  final Pet pet;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onReportLost;
  final VoidCallback onTag;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = BarkPalette.of(context);

    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PetAvatar(photoBase64: pet.photoBase64, size: 62),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pet.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                      ),
                    ),
                    Text(
                      pet.breed.isEmpty ? 'Breed not provided' : pet.breed,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit',
                onPressed: onEdit,
                icon: Icon(Icons.edit_outlined, color: scheme.primary),
              ),
              IconButton(
                tooltip: 'Remove',
                onPressed: onDelete,
                icon: Icon(Icons.delete_outline, color: palette.danger),
              ),
            ],
          ),
          if (pet.description.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(pet.description, style: const TextStyle(height: 1.35)),
          ],
          const SizedBox(height: 10),
          if (pet.ownerName.isNotEmpty || pet.ownerEmail.isNotEmpty)
            Row(
              children: [
                const Icon(Icons.person_outline, size: 17, color: Color(0xFF8B5CF6)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    [pet.ownerName, pet.ownerEmail]
                        .where((s) => s.isNotEmpty)
                        .join('  •  '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            )
          else
            Text(
              'Owner details missing — tap Edit to add your name and email.',
              style: TextStyle(fontSize: 12.5, color: palette.warning),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: pet.tagId == null
                    ? null
                    : () {
                        Clipboard.setData(ClipboardData(text: pet.tagId!));
                        showAppSnack(context, 'Tag ID copied');
                      },
                child: StatusPill(
                  label: pet.tagId == null ? 'No tag ID yet' : 'Tag ${pet.tagId}',
                  color: scheme.primary,
                  icon: Icons.sell_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onTag,
                  icon: const Icon(Icons.sensors, size: 18),
                  label: const Text('Tag mode'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFEC4899),
                    side: const BorderSide(color: Color(0xFFEC4899)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onReportLost,
                  icon: const Icon(Icons.campaign_rounded, size: 18),
                  label: const Text('Report lost'),
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.warning,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
