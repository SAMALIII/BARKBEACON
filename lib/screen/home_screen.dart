
import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../services/app_nav.dart';
import '../services/pet_service.dart';
import '../theme/theme_controller.dart';
import '../widgets/app_widgets.dart';
import 'report_lost_screen.dart';
import 'tag_mode_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.active = true});

  /// True while the Home tab is visible (used to refresh the numbers).
  final bool active;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final PetService _petService = PetService();

  int? _lostCount;
  int? _petCount;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _loadStats();
    }
  }

  Future<void> _loadStats() async {
    try {
      final lost = await _petService.getLostPetLocations();
      final pets = await _petService.getPetProfiles();

      if (!mounted) return;

      setState(() {
        _lostCount = lost.length;
        _petCount = pets.length;
      });
    } catch (_) {
      // Offline: keep the dashes.
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark =
        Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _loadStats,
        child: ListView(
          padding: EdgeInsets.zero,
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            // SOLID DEEP TEAL HEADER
            Container(
              decoration: const BoxDecoration(
                color: Color(0xFF1A4C59),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(32),
                  bottomRight: Radius.circular(32),
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    20, 0, 20, 22,
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          IconButton(
                            tooltip: isDark
                                ? 'Switch to light mode'
                                : 'Switch to dark mode',
                            onPressed: () =>
                                ThemeController.instance.toggle(context),
                            icon: Icon(
                              isDark
                                  ? Icons.light_mode_rounded
                                  : Icons.dark_mode_rounded,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),

                      Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(26),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.25),
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.pets,
                          size: 46,
                          color: AppColors.secondaryBlue,
                        ),
                      ),

                      const SizedBox(height: 8),

                      const Text(
                        'BarkBeacon',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: 0.5,
                        ),
                      ),

                      const SizedBox(height: 4),

                      const Text(
                        'Find Your Furry Friend',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFBFD4FF),
                        ),
                      ),

                      const SizedBox(height: 10),

                      const Text(
                        'A community-powered network to find lost pets '
                        'and keep them safe.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white70,
                          height: 1.4,
                        ),
                      ),

                      const SizedBox(height: 18),

                      Row(
                        children: [
                          Expanded(
                            child: _StatTile(
                              icon: Icons.warning_amber_rounded,
                              value: _lostCount,
                              label: 'Lost pets nearby',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _StatTile(
                              icon: Icons.favorite_rounded,
                              value: _petCount,
                              label: 'Registered pets',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // HOME SCREEN FEATURES
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeader('Explore BarkBeacon'),

                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.3,
                    children: [
                      _FeatureTile(
                        icon: Icons.campaign_rounded,
                        title: 'Report a Lost Pet',
                        subtitle: 'Create a lost pet report',
                        color: BarkPalette.of(context).warning,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                const ReportLostScreen(),
                          ),
                        ),
                      ),

                      _FeatureTile(
                        icon: Icons.location_on_rounded,
                        title: 'Find a Pet',
                        subtitle: 'Lost pets on the map',
                        color: scheme.primary,
                        onTap: () =>
                            AppNav.instance.goTo(AppTab.map),
                      ),

                      _FeatureTile(
                        icon: Icons.bluetooth_searching,
                        title: 'Bluetooth Scanner',
                        subtitle: 'Detect nearby pet tags',
                        color: const Color(0xFF0EA5E9),
                        onTap: () =>
                            AppNav.instance.goTo(AppTab.scanner),
                      ),

                      _FeatureTile(
                        icon: Icons.radar,
                        title: 'Pet Radar',
                        subtitle: 'Follow the compass to your pet',
                        color: BarkPalette.of(context).success,
                        onTap: () =>
                            AppNav.instance.openRadar(),
                      ),

                      _FeatureTile(
                        icon: Icons.pets,
                        title: 'My Pet Profile',
                        subtitle: 'Photo, owner and tag details',
                        color: const Color(0xFF8B5CF6),
                        onTap: () =>
                            AppNav.instance.goTo(AppTab.profile),
                      ),

                      _FeatureTile(
                        icon: Icons.sensors,
                        title: 'Use as Pet Tag',
                        subtitle: 'Make this phone a beacon',
                        color: const Color(0xFFEC4899),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                const TagModeScreen(),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 22),

                  const SectionHeader('How it works'),

                  const AppCard(
                    child: Column(
                      children: [
                        _Step(
                          number: 1,
                          title: 'Register your pet',
                          text: 'Add a photo and your contact details. '
                              'Your pet gets its own tag ID.',
                        ),
                        SizedBox(height: 14),
                        _Step(
                          number: 2,
                          title: 'Turn on its tag',
                          text: 'A BarkBeacon tag (or a phone in Tag Mode) '
                              'broadcasts the pet\'s ID over Bluetooth.',
                        ),
                        SizedBox(height: 14),
                        _Step(
                          number: 3,
                          title: 'Scan and follow the radar',
                          text: 'The scanner measures signal strength and '
                              'the radar compass guides you closer.',
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 22),

                  Center(
                    child: Text(
                      'Together, we bring pets home.',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// STATISTICS TILE
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final int? value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value?.toString() ?? '–',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// FEATURE TILE
class _FeatureTile extends StatelessWidget {
  const _FeatureTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              icon,
              color: color,
              size: 26,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14.5,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: Theme.of(context)
                  .colorScheme
                  .onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// HOW IT WORKS STEP
class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.title,
    required this.text,
  });

  final int number;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 15,
          backgroundColor: scheme.primary,
          child: Text(
            '$number',
            style: TextStyle(
              color: scheme.onPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                text,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
