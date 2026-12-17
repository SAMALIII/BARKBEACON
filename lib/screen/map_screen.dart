import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_colors.dart';
import '../models/pet.dart';
import '../services/app_nav.dart';
import '../services/pet_service.dart';
import '../widgets/app_widgets.dart';
import 'report_lost_screen.dart';

enum _LocationAction { none, appSettings, locationSettings }

class MapScreen extends StatefulWidget {
  final bool selectLocation;

  /// True while the Map tab is visible (refreshes the markers on return).
  final bool active;

  const MapScreen({
    super.key,
    this.selectLocation = false,
    this.active = true,
  });

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  // Lost-pet marker colour (strong red so it stands out on the map tiles).
  static const Color _lostPetColor = Color(0xFFE53935);

  // Greyscale + invert, makes OpenStreetMap tiles dark in dark mode.
  static const List<double> _darkTileMatrix = <double>[
    -0.2126, -0.7152, -0.0722, 0, 255, //
    -0.2126, -0.7152, -0.0722, 0, 255, //
    -0.2126, -0.7152, -0.0722, 0, 255, //
    0, 0, 0, 1, 0,
  ];

  final MapController _mapController = MapController();
  final PetService _petService = PetService();

  static const LatLng _defaultLocation = LatLng(7.2083, 79.8358);

  LatLng? _currentLocation;
  String? _locationMessage;
  _LocationAction _locationAction = _LocationAction.none;

  bool _mapReady = false;
  LatLng? _pendingMove;

  bool _loadingLocation = true;
  bool _loadingLostPets = true;

  final List<Map<String, dynamic>> _lostPetLocations = [];

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();

    if (!widget.selectLocation) {
      _loadLostPetLocations();
    }
  }

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active && !widget.selectLocation) {
      _refreshLostPets();
    }
  }

  // Sort reports so the most recently created report appears first.
  int _createdAtMillis(Map<String, dynamic> pet) {
    final value = pet['createdAt'];

    if (value == null) return 0;
    if (value is DateTime) return value.millisecondsSinceEpoch;

    try {
      return (value as dynamic).toDate().millisecondsSinceEpoch as int;
    } catch (_) {
      return 0;
    }
  }

  double? _distanceMetres(Map<String, dynamic> pet) {
    if (_currentLocation == null ||
        pet['latitude'] is! num ||
        pet['longitude'] is! num) {
      return null;
    }
    return Geolocator.distanceBetween(
      _currentLocation!.latitude,
      _currentLocation!.longitude,
      (pet['latitude'] as num).toDouble(),
      (pet['longitude'] as num).toDouble(),
    );
  }

  // Calculate distance from the current GPS location.
  String _distanceFromCurrentLocation(Map<String, dynamic> pet) {
    final distanceMetres = _distanceMetres(pet);
    if (distanceMetres == null) return 'Distance unavailable';

    if (distanceMetres < 1000) {
      return 'Last seen ${distanceMetres.round()} m away';
    }

    return 'Last seen ${(distanceMetres / 1000).toStringAsFixed(1)} km away';
  }

  /// Nearest first when GPS is available, otherwise newest first.
  List<Map<String, dynamic>> get _sortedPets {
    final pets = List<Map<String, dynamic>>.from(_lostPetLocations);
    if (_currentLocation != null) {
      pets.sort((a, b) =>
          (_distanceMetres(a) ?? double.infinity)
              .compareTo(_distanceMetres(b) ?? double.infinity));
    } else {
      pets.sort((a, b) => _createdAtMillis(b).compareTo(_createdAtMillis(a)));
    }
    return pets;
  }

  Future<void> _loadLostPetLocations() async {
    try {
      final pets = await _petService.getLostPetLocations();

      if (!mounted) return;

      setState(() {
        _lostPetLocations
          ..clear()
          ..addAll(
            pets.where(
              (pet) => pet['latitude'] is num && pet['longitude'] is num,
            ),
          );
      });
    } catch (e) {
      debugPrint('Error loading Lost Pet markers: $e');

      if (mounted) {
        showAppSnack(context, 'Could not load saved Lost Pet markers.');
      }
    } finally {
      if (mounted) {
        setState(() => _loadingLostPets = false);
      }
    }
  }

  Future<void> _getCurrentLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        _showLocationMessage(
          'Please enable your device location.',
          _LocationAction.locationSettings,
        );
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        _showLocationMessage(
          'Location permission was denied. Tap the location button to try again.',
          _LocationAction.none,
        );
        return;
      }

      if (permission == LocationPermission.deniedForever) {
        _showLocationMessage(
          'Location permission is blocked. Enable it in app settings.',
          _LocationAction.appSettings,
        );
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );

      if (!mounted) return;

      final location = LatLng(position.latitude, position.longitude);

      setState(() {
        _currentLocation = location;
        _locationMessage = null;
        _locationAction = _LocationAction.none;
      });

      _moveMap(location, 16);
    } catch (e) {
      _showLocationMessage(
        'Could not get your location. Please try again.',
        _LocationAction.none,
      );
      debugPrint('GPS error: $e');
    } finally {
      if (mounted) {
        setState(() => _loadingLocation = false);
      }
    }
  }

  /// Moves the map, or remembers the move until the map is ready
  /// (calling the controller too early throws).
  void _moveMap(LatLng point, double zoom) {
    if (!_mapReady) {
      _pendingMove = point;
      return;
    }
    try {
      _mapController.move(point, zoom);
    } catch (e) {
      debugPrint('Map move failed: $e');
    }
  }

  void _showLocationMessage(String message, _LocationAction action) {
    if (!mounted) return;

    setState(() {
      _locationMessage = message;
      _locationAction = action;
    });
  }

  void _openPetRadar(Map<String, dynamic> pet) {
    final latitude = pet['latitude'];
    final longitude = pet['longitude'];

    if (latitude is! num || longitude is! num) {
      showAppSnack(context, 'Pet location is unavailable.');
      return;
    }

    // Switch to the Radar tab aimed at this pet.
    AppNav.instance.openRadar(RadarTarget.fromReport(pet));
  }

  Future<void> _contactOwner(Map<String, dynamic> pet) async {
    final email = pet['ownerEmail']?.toString() ?? '';
    final petName = (pet['petname'] ?? 'your pet').toString();
    if (email.isEmpty) return;

    final subject = Uri.encodeComponent('BarkBeacon: I may have found $petName');
    final body = Uri.encodeComponent(
      'Hello, I saw your lost-pet report for $petName on BarkBeacon.',
    );
    final uri = Uri.parse('mailto:$email?subject=$subject&body=$body');

    try {
      final launched = await launchUrl(uri);
      if (!launched && mounted) {
        showAppSnack(context, 'No email app found. Owner email: $email');
      }
    } catch (_) {
      if (mounted) showAppSnack(context, 'No email app found. Owner email: $email');
    }
  }
    

  
Future<void> _confirmUpdatePetLocation(
  BuildContext sheetContext,
  Map<String, dynamic> pet,
) async {
  final petName = (pet['petname'] ?? 'Lost Pet').toString();
  final reportId = pet['id']?.toString();

  if (reportId == null || reportId.isEmpty) {
    showAppSnack(context, 'Could not find this pet report.');
    return;
  }

  final confirmed = await showDialog<bool>(
    context: sheetContext,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Update last-known location?'),
      content: Text(
        'Use your phone\'s current GPS location as $petName\'s '
        'new last-known location? Only do this if you have spotted the pet there.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Continue'),
        ),
      ],
    ),
  );


if (confirmed != true || !mounted) return;

try {
  final serviceEnabled =
      await Geolocator.isLocationServiceEnabled();

  if (!mounted) return;

  if (!serviceEnabled) {
    showAppSnack(context, 'Please enable your phone location.');
    return;
  }

  var permission = await Geolocator.checkPermission();

  if (!mounted) return;

  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();

    if (!mounted) return;
  }

  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever) {
    showAppSnack(context, 'Location permission is required.');
    return;
  }

  final position = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      timeLimit: Duration(seconds: 15),
    ),
  );

  if (!mounted) return;


    await _petService.updateLostPetLocation(
      reportId: reportId,
      latitude: position.latitude,
      longitude: position.longitude,
    );

    if (!mounted) return;

    setState(() => _loadingLostPets = true);
    await _loadLostPetLocations();

    if (!mounted) return;

    if (sheetContext.mounted) {
      Navigator.pop(sheetContext);
    }

    showAppSnack(context, '$petName\'s location updated successfully!');
  } catch (e) {
    debugPrint('Error updating pet location: $e');

    if (mounted) {
      showAppSnack(context, 'Could not update the pet location. Try again.');
    }
  }
}


  Future<void> _confirmMarkAsFound(
    BuildContext sheetContext,
    Map<String, dynamic> pet,
  ) async {
    final petName = (pet['petname'] ?? 'Lost Pet').toString();
    final reportId = pet['id']?.toString();

    if (reportId == null || reportId.isEmpty) {
      showAppSnack(context, 'Could not find this pet report.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: sheetContext,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Mark as found?'),
        content: Text('This removes $petName from the lost pets map.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Yes, found'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (sheetContext.mounted) Navigator.pop(sheetContext);

    try {
      await _petService.markLostPetAsFound(reportId);

      if (!mounted) return;

      setState(() {
        _lostPetLocations.removeWhere(
          (item) => item['id']?.toString() == reportId,
        );
      });

      showAppSnack(context, '$petName marked as found!');
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, 'Could not mark this pet as found. Please try again.');
      debugPrint('Error marking pet as found: $e');
    }
  }

  void _showPetDetails(Map<String, dynamic> pet) {
    final petName = (pet['petname'] ?? 'Lost Pet').toString();
    final breed = (pet['breed'] ?? 'Unknown').toString();
    final colour = (pet['colour'] ?? 'Unknown').toString();
    final description =
        (pet['description'] ?? 'No description available.').toString();
    final dateLost = pet['dateLost']?.toString();
    final ownerName = pet['ownerName']?.toString() ?? '';
    final ownerEmail = pet['ownerEmail']?.toString() ?? '';
    final photo = pet['photoBase64']?.toString();
    final latitude = pet['latitude'];
    final longitude = pet['longitude'];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        final palette = BarkPalette.of(sheetContext);

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.4,
          maxChildSize: 0.92,
          builder: (context, controller) {
            return ListView(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
              children: [
                Row(
                  children: [
                    PetAvatar(
                      photoBase64: photo,
                      size: 76,
                      borderColor: _lostPetColor,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            petName,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const StatusPill(
                            label: 'Reported lost',
                            color: _lostPetColor,
                            icon: Icons.location_on,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _detailRow(sheetContext, Icons.category_outlined, 'Breed', breed),
                _detailRow(sheetContext, Icons.palette_outlined, 'Colour', colour),
                _detailRow(sheetContext, Icons.description_outlined, 'Description', description),
                if (dateLost != null && dateLost.isNotEmpty)
                  _detailRow(sheetContext, Icons.calendar_month_outlined, 'Date lost', dateLost),
                _detailRow(
                  sheetContext,
                  Icons.my_location,
                  'Last-seen location',
                  '${latitude ?? 'Unavailable'}, ${longitude ?? 'Unavailable'}',
                ),
                _detailRow(
                  sheetContext,
                  Icons.social_distance,
                  'Distance',
                  _distanceFromCurrentLocation(pet),
                ),
                if (ownerName.isNotEmpty || ownerEmail.isNotEmpty)
                  AppCard(
                    margin: const EdgeInsets.only(top: 6, bottom: 12),
                    child: Row(
                      children: [
                        Icon(Icons.person_outline, color: scheme.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ownerName.isEmpty ? 'Contact' : ownerName,
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                              if (ownerEmail.isNotEmpty)
                                Text(
                                  ownerEmail,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (ownerEmail.isNotEmpty)
                          FilledButton.tonal(
                            onPressed: () => _contactOwner(pet),
                            child: const Text('Contact'),
                          ),
                      ],
                    ),
                  ),
                SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        _confirmUpdatePetLocation(sheetContext, pet),
                    icon: const Icon(Icons.my_location),
                    label: const Text('Update Last Known Location'),
                  ),
                ),
                const SizedBox(height: 10),
                const SizedBox(height: 8),
                SizedBox(
                  height: 50,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _openPetRadar(pet);
                    },
                    icon: const Icon(Icons.radar),
                    label: const Text(
                      'Track on Radar',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.pop(sheetContext);

                          final result = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ReportLostScreen(
                                existingReport: Map<String, dynamic>.from(pet),
                              ),
                            ),
                          );

                          if (result == true && mounted) {
                            setState(() => _loadingLostPets = true);
                            await _loadLostPetLocations();
                          }
                        },
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Edit'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _confirmMarkAsFound(sheetContext, pet),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: palette.success,
                        ),
                        icon: const Icon(Icons.check_circle_outline, size: 18),
                        label: const Text('Mark as Found'),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _detailRow(BuildContext context, IconData icon, String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: scheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(value, style: const TextStyle(height: 1.3)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Horizontal list of active lost pets (nearest first).
  Widget _buildPetStrip() {
    final scheme = Theme.of(context).colorScheme;

    if (_loadingLostPets && _lostPetLocations.isEmpty) {
      return _stripMessage(
        icon: Icons.hourglass_empty,
        title: 'Loading lost pets...',
        subtitle: 'Getting the latest reports',
      );
    }

    final pets = _sortedPets;
    if (pets.isEmpty) {
      return _stripMessage(
        icon: Icons.pets,
        title: 'No active lost pets',
        subtitle: 'Be the first to report a lost pet.',
      );
    }

    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: pets.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final pet = pets[index];
          final distance = _distanceMetres(pet);
          final distanceText = distance == null
              ? 'Distance unavailable'
              : distance < 1000
                  ? '${distance.round()} m away'
                  : '${(distance / 1000).toStringAsFixed(1)} km away';

          return SizedBox(
            width: 250,
            child: AppCard(
              padding: const EdgeInsets.all(10),
              onTap: () {
                final lat = pet['latitude'];
                final lon = pet['longitude'];
                if (lat is num && lon is num) {
                  _moveMap(LatLng(lat.toDouble(), lon.toDouble()), 16);
                }
                _showPetDetails(pet);
              },
              child: Row(
                children: [
                  PetAvatar(
                    photoBase64: pet['photoBase64']?.toString(),
                    size: 56,
                    borderColor: _lostPetColor,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (pet['petname'] ?? 'Lost Pet').toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          (pet['breed'] ?? 'Unknown').toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          distanceText,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: scheme.primary),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _stripMessage({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: scheme.primary.withValues(alpha: 0.12),
            child: Icon(icon, color: scheme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                Text(subtitle, style: TextStyle(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openReportLostScreen() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ReportLostScreen()),
    );

    if (!mounted) return;

    setState(() {
      _loadingLostPets = true;
    });

    await _loadLostPetLocations();
  }

  Future<void> _refreshLostPets() async {
    if (_loadingLostPets) return;

    setState(() {
      _loadingLostPets = true;
    });

    await _loadLostPetLocations();
  }

  Widget _overlayCard(Widget child) {
    return Positioned(
      top: 12,
      left: 12,
      right: 12,
      child: Card(
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Padding(padding: const EdgeInsets.all(10), child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mapCenter = _currentLocation ?? _defaultLocation;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          widget.selectLocation ? 'Select Last-Seen Location' : 'Find a Pet',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (!widget.selectLocation)
            IconButton(
              tooltip: 'Refresh lost pets',
              onPressed: _refreshLostPets,
              icon: const Icon(Icons.refresh),
            ),
          if (widget.selectLocation)
            IconButton(
              tooltip: 'Location selection help',
              icon: const Icon(Icons.info_outline),
              onPressed: () {
                showAppSnack(context, 'Tap the map to select the last-seen location.');
              },
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: Column(
                  children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        clipBehavior: Clip.hardEdge,
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          border: Border.all(color: scheme.outlineVariant),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Stack(
                          children: [
                            FlutterMap(
                              mapController: _mapController,
                              options: MapOptions(
                                initialCenter: mapCenter,
                                initialZoom: 14,
                                onMapReady: () {
                                  _mapReady = true;
                                  final pending = _pendingMove;
                                  if (pending != null) {
                                    _pendingMove = null;
                                    _moveMap(pending, 16);
                                  }
                                },
                                onTap: (tapPosition, point) {
                                  if (widget.selectLocation) {
                                    Navigator.pop(context, point);
                                  }
                                },
                              ),
                              children: [
                                TileLayer(
                                  urlTemplate:
                                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                  userAgentPackageName: 'com.example.barkbeacon',
                                  tileBuilder: isDark
                                      ? (context, tileWidget, tile) => ColorFiltered(
                                            colorFilter: const ColorFilter.matrix(
                                              _darkTileMatrix,
                                            ),
                                            child: tileWidget,
                                          )
                                      : null,
                                ),
                                if (_currentLocation != null)
                                  MarkerLayer(
                                    markers: [
                                      Marker(
                                        point: _currentLocation!,
                                        width: 50,
                                        height: 50,
                                        child: Icon(
                                          Icons.my_location,
                                          color: scheme.primary,
                                          size: 35,
                                        ),
                                      ),
                                    ],
                                  ),
                                if (!widget.selectLocation)
                                  MarkerLayer(
                                    markers: _lostPetLocations.map((pet) {
                                      final location = LatLng(
                                        (pet['latitude'] as num).toDouble(),
                                        (pet['longitude'] as num).toDouble(),
                                      );

                                      final petName =
                                          (pet['petname'] ?? 'Lost Pet').toString();

                                      return Marker(
                                        point: location,
                                        width: 140,
                                        height: 75,
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () => _showPetDetails(pet),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                constraints: const BoxConstraints(
                                                  maxWidth: 135,
                                                ),
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 4,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Colors.white,
                                                  borderRadius: BorderRadius.circular(8),
                                                  border: Border.all(color: _lostPetColor),
                                                ),
                                                child: Text(
                                                  petName,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  textAlign: TextAlign.center,
                                                  style: const TextStyle(
                                                    color: AppColors.primaryNavy,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                              const Icon(
                                                Icons.location_on,
                                                color: _lostPetColor,
                                                size: 38,
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                              ],
                            ),
                            if (_loadingLocation)
                              _overlayCard(
                                const Text(
                                  'Finding your location...',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            if (_locationMessage != null)
                              _overlayCard(
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(_locationMessage!, textAlign: TextAlign.center),
                                    if (_locationAction != _LocationAction.none)
                                      TextButton(
                                        onPressed: () {
                                          if (_locationAction ==
                                              _LocationAction.appSettings) {
                                            Geolocator.openAppSettings();
                                          } else {
                                            Geolocator.openLocationSettings();
                                          }
                                        },
                                        child: Text(
                                          _locationAction == _LocationAction.appSettings
                                              ? 'Open app settings'
                                              : 'Open location settings',
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            if (!widget.selectLocation)
                              Positioned(
                                left: 12,
                                bottom: 12,
                                child: Card(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 7,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.location_on,
                                          color: _lostPetColor,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          _loadingLostPets
                                              ? 'Loading Lost Pets...'
                                              : 'Lost Pets: ${_lostPetLocations.length}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            Positioned(
                              right: 12,
                              bottom: 12,
                              child: FloatingActionButton.small(
                                heroTag: widget.selectLocation
                                    ? 'selectLocationGpsButton'
                                    : 'currentLocationButton',
                                onPressed: () {
                                  setState(() {
                                    _loadingLocation = true;
                                    _locationMessage = null;
                                    _locationAction = _LocationAction.none;
                                  });
                                  _getCurrentLocation();
                                },
                                child: const Icon(Icons.my_location),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (widget.selectLocation)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: Text(
                          'Tap the map where your pet was last seen.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    const SizedBox(height: 12),
                    if (!widget.selectLocation) _buildPetStrip(),
                  ],
                ),
              ),
            ),
            if (!widget.selectLocation)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton.icon(
                    onPressed: _openReportLostScreen,
                    icon: const Icon(Icons.campaign_outlined),
                    label: const Text(
                      'Report a Lost Pet',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              )
            else
              const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
