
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

  String _myName = '';
  String _myEmail = '';

  @override
  void initState() {
    super.initState();
    _loadOwner();
    _loadPets();
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _loadPets(showSpinner: false);
    }
  }

  Future<void> _loadOwner() async {
    final name = await AppPrefs.ownerName() ?? '';
    final email = await AppPrefs.ownerEmail() ?? '';

    if (!mounted) return;

    setState(() {
      _myName = name;
      _myEmail = email;
    });
  }

  Future<void> _editOwner() async {
    final nameController = TextEditingController(text: _myName);
    final emailController = TextEditingController(text: _myEmail);

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Edit my profile'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Your name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Save changes'),
            ),
          ],
        );
      },
    );

    final name = nameController.text.trim();
    final email = emailController.text.trim();

    nameController.dispose();
    emailController.dispose();

    if (ok == true) {
      await AppPrefs.saveOwner(name, email);
      await _loadOwner();
    }
  }

  Future<void> _loadPets({bool showSpinner = true}) async {
    if (showSpinner && mounted) {
      setState(() => _isLoading = true);
    }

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

      setState(() {
        _loadError = 'Could not load pets. Check your connection.';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _openForm([Pet? pet]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PetFormScreen(pet: pet),
      ),
    );

    if (saved == true) {
      await _loadPets(showSpinner: false);
    }
  }

  Future<void> _deletePet(Pet pet) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text('Remove ${pet.name}?'),
          content: const Text(
            'This deletes the pet profile and its tag ID. '
            'Existing lost reports are not affected.',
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
                style: TextStyle(
                  color: BarkPalette.of(context).danger,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      await _petService.deletePetProfile(pet.id);

      if (!mounted) return;

      showAppSnack(context, '${pet.name} removed.');
      await _loadPets(showSpinner: false);
    } catch (_) {
      if (mounted) {
        showAppSnack(context, 'Could not remove the pet. Try again.');
      }
    }
  }

  Future<void> _reportLost(Pet pet) async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ReportLostScreen(initialPetId: pet.id),
      ),
    );
  }

  void _openTagMode(Pet pet) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TagModeScreen(initialPet: pet),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = BarkPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: const Text(
          'My Profile',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 22,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Edit my profile',
            onPressed: _editOwner,
            icon: const Icon(Icons.edit_outlined),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadPets(showSpinner: false),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 30),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            // Owner profile header
            _buildOwnerHeader(palette),

            const SizedBox(height: 26),

            // Quick actions
            _buildSectionTitle(
              'Quick actions',
              'Your BarkBeacon shortcuts',
            ),

            const SizedBox(height: 13),

            _buildQuickActions(palette),

            const SizedBox(height: 27),

            // Registered pets
            Row(
              children: [
                Expanded(
                  child: _buildSectionTitle(
                    'My registered pets',
                    '${_pets.length} pet${_pets.length == 1 ? '' : 's'} added',
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => _openForm(),
                  icon: const Icon(Icons.add, size: 19),
                  label: const Text('Add pet'),
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 11,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 13),

            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 35),
                child: Center(
                  child: CircularProgressIndicator(),
                ),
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
                message:
                    'Add your pet details so the BarkBeacon community '
                    'can help if your pet goes missing.',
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

            const SizedBox(height: 24),

            // Appearance
            _buildSectionTitle(
              'Appearance',
              'Customise how BarkBeacon looks',
            ),

            const SizedBox(height: 13),

            AppCard(
              child: ListenableBuilder(
                listenable: ThemeController.instance,
                builder: (context, _) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: palette.accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.palette_outlined,
                              color: palette.accent,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'App theme',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                                SizedBox(height: 3),
                                Text(
                                  'Choose your preferred appearance',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 17),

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
                          selected: {
                            ThemeController.instance.mode,
                          },
                          onSelectionChanged: (selection) {
                            ThemeController.instance.setMode(
                              selection.first,
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),

            const SizedBox(height: 24),

            // Privacy information
            _buildSectionTitle(
              'Privacy & information',
              'A few things to know',
            ),

            const SizedBox(height: 13),

            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: palette.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          Icons.shield_outlined,
                          color: palette.primary,
                        ),
                      ),
                      const SizedBox(width: 11),
                      const Expanded(
                        child: Text(
                          'Your privacy matters',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  Text(
                    'Your name and email are only shown on a lost-pet '
                    'report and are used for the "Contact owner" button.\n\n'
                    'Bluetooth distance is an estimate: walls, bodies '
                    'and phone models can affect the signal.\n\n'
                    'A phone cannot recognise a pet by itself. It needs '
                    'a BarkBeacon tag (or a phone in Tag Mode) on the pet.',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.6,
                      color: palette.muted,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            Center(
              child: Text(
                'BarkBeacon • Helping pets find their way home',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: palette.muted,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOwnerHeader(BarkPalette palette) {
    final displayName = _myName.isEmpty ? 'Pet Owner' : _myName;

    final subtitle = _myEmail.isNotEmpty
        ? _myEmail
        : _pets.isEmpty
            ? 'Welcome to BarkBeacon'
            : '${_pets.length} registered pet'
                '${_pets.length == 1 ? '' : 's'}';

    return Container(
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            palette.heroStart,
            palette.heroEnd,
          ],
        ),
        borderRadius: BorderRadius.circular(25),
        boxShadow: [
          BoxShadow(
            color: palette.primary.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 66,
                height: 66,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.17),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.45),
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.person_rounded,
                  color: Colors.white,
                  size: 34,
                ),
              ),

              const SizedBox(width: 15),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'WELCOME BACK',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 10,
                        letterSpacing: 1.6,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),

              IconButton(
                tooltip: 'Edit profile',
                onPressed: _editOwner,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.15),
                ),
                icon: const Icon(
                  Icons.edit_outlined,
                  color: Colors.white,
                  size: 21,
                ),
              ),
            ],
          ),

          const SizedBox(height: 22),

          Container(
            height: 1,
            color: Colors.white.withValues(alpha: 0.2),
          ),

          const SizedBox(height: 15),

          Row(
            children: [
              const Icon(
                Icons.pets_rounded,
                color: Color(0xFFFFEEDB),
                size: 19,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Your pets, all in one place',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),
              Text(
                '${_pets.length} registered',
                style: const TextStyle(
                  color: Color(0xFFFFEEDB),
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title, String subtitle) {
    final palette = BarkPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w900,
            color: palette.text,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 11.5,
            color: palette.muted,
          ),
        ),
      ],
    );
  }

  Widget _buildQuickActions(BarkPalette palette) {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 11,
      crossAxisSpacing: 11,
      childAspectRatio: 1.03,
      children: [
        _QuickAction(
          icon: Icons.home_rounded,
          label: 'Home',
          color: palette.primary,
          onTap: () => AppNav.instance.goTo(AppTab.home),
        ),
        _QuickAction(
          icon: Icons.map_rounded,
          label: 'Find a Pet',
          color: palette.danger,
          onTap: () => AppNav.instance.goTo(AppTab.map),
        ),
        _QuickAction(
          icon: Icons.bluetooth_searching,
          label: 'Scanner',
          color: palette.accent,
          onTap: () => AppNav.instance.goTo(AppTab.scanner),
        ),
        _QuickAction(
          icon: Icons.radar,
          label: 'Radar',
          color: palette.success,
          onTap: () => AppNav.instance.openRadar(),
        ),
        _QuickAction(
          icon: Icons.campaign_rounded,
          label: 'Report Lost',
          color: palette.warning,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const ReportLostScreen(),
            ),
          ),
        ),
        _QuickAction(
          icon: Icons.sensors,
          label: 'Tag Mode',
          color: palette.accent,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const TagModeScreen(),
            ),
          ),
        ),
      ],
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
    final palette = BarkPalette.of(context);

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        vertical: 13,
        horizontal: 5,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.13),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              color: color,
              size: 23,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: palette.text,
            ),
          ),
        ],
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
    final palette = BarkPalette.of(context);
    final scheme = Theme.of(context).colorScheme;

    return AppCard(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Pet identity row
          Row(
            children: [
              PetAvatar(
                photoBase64: pet.photoBase64,
                size: 66,
              ),

              const SizedBox(width: 13),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pet.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                        color: palette.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      pet.breed.isEmpty
                          ? 'Breed not provided'
                          : pet.breed,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.muted,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: palette.success.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Registered pet',
                        style: TextStyle(
                          color: palette.success,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              PopupMenuButton<String>(
                tooltip: 'Pet options',
                onSelected: (value) {
                  if (value == 'edit') onEdit();
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 19),
                        SizedBox(width: 10),
                        Text('Edit pet'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline, size: 19),
                        SizedBox(width: 10),
                        Text('Remove pet'),
                      ],
                    ),
                  ),
                ],
                child: Padding(
                  padding: const EdgeInsets.all(7),
                  child: Icon(
                    Icons.more_vert,
                    color: palette.muted,
                  ),
                ),
              ),
            ],
          ),

          if (pet.description.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                pet.description,
                style: TextStyle(
                  height: 1.4,
                  fontSize: 12.5,
                  color: palette.text,
                ),
              ),
            ),
          ],

          const SizedBox(height: 13),

          // Owner details
          if (pet.ownerName.isNotEmpty || pet.ownerEmail.isNotEmpty)
            Row(
              children: [
                Icon(
                  Icons.person_outline,
                  size: 17,
                  color: palette.muted,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    [
                      pet.ownerName,
                      pet.ownerEmail,
                    ].where((s) => s.isNotEmpty).join('  •  '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: palette.muted,
                    ),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 16,
                  color: palette.warning,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Owner details missing — tap Edit to add your name and email.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: palette.warning,
                    ),
                  ),
                ),
              ],
            ),

          const SizedBox(height: 13),

          // Tag ID
          InkWell(
            borderRadius: BorderRadius.circular(30),
            onTap: pet.tagId == null
                ? null
                : () {
                    Clipboard.setData(
                      ClipboardData(text: pet.tagId!),
                    );
                    showAppSnack(context, 'Tag ID copied');
                  },
            child: Row(
              children: [
                Icon(
                  Icons.sell_outlined,
                  size: 17,
                  color: palette.primary,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    pet.tagId == null
                        ? 'No tag ID assigned'
                        : 'Tag ID: ${pet.tagId}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: palette.primary,
                    ),
                  ),
                ),
                if (pet.tagId != null)
                  Icon(
                    Icons.copy_rounded,
                    size: 15,
                    color: palette.muted,
                  ),
              ],
            ),
          ),

          const SizedBox(height: 15),

          // Pet actions
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onTag,
                  icon: const Icon(
                    Icons.sensors,
                    size: 17,
                  ),
                  label: const Text(
                    'Tag mode',
                    maxLines: 1,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.primary,
                    side: BorderSide(
                      color: palette.primary.withValues(alpha: 0.55),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    textStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 9),

              Expanded(
                child: FilledButton.icon(
                  onPressed: onReportLost,
                  icon: const Icon(
                    Icons.campaign_rounded,
                    size: 17,
                  ),
                  label: const Text(
                    'Report lost',
                    maxLines: 1,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.danger,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    textStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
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
