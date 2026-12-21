import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/angle_utils.dart';
import '../core/proximity.dart';
import '../core/radar_logic.dart';
import '../models/pet.dart';
import '../services/app_nav.dart';
import '../services/ble_permissions.dart';
import '../services/ble_service.dart';
import '../services/compass_service.dart';
import '../services/pet_service.dart';
import '../services/tag_directory.dart';
import '../app_colors.dart';
import '../widgets/app_widgets.dart';
import '../widgets/radar_painter.dart';

enum _RadarMode { searching, bluetooth, gps, outOfRange }

/// Live pet radar.
///
///  * Compass: the radar rotates with the phone (native rotation-vector sensor).
///  * Bluetooth: distance from signal strength (RSSI). Direction is estimated
///    by remembering where the signal was strongest while you turn around.
///  * GPS: when the target has a last-seen location, its true bearing and
///    distance are shown (useful from far away, before Bluetooth range).
class RadarScreen extends StatefulWidget {
  const RadarScreen({super.key, this.active = true});

  final bool active;

  @override
  State<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends State<RadarScreen>
    with SingleTickerProviderStateMixin {
  final BleScanService _ble = BleScanService.instance;
  final CompassService _compass = CompassService.instance;
  final AppNav _nav = AppNav.instance;
  final PetService _petService = PetService();

  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );

  StreamSubscription<CompassReading>? _compassSub;
  StreamSubscription<Position>? _gpsSub;

  bool _resumed = false;

  // compass
  bool _compassAvailable = true;
  int _compassAccuracy = 3;
  double _declination = 0;
  double? _rawHeading; // true heading, as measured
  double _displayHeading = 0; // smoothed, drives the drawing

  // gps
  Position? _position;
  String? _gpsMessage;

  // target
  RadarTarget? _target; // explicit target (null = auto strongest tag)
  String? _autoKey;
  TagInfo? _info;
  String? _infoTagId;

  // Bluetooth direction estimation
  final DirectionEstimator _direction = DirectionEstimator();
  DateTime? _lastFedSeen;
  bool _wasNear = false;

  @override
  void initState() {
    super.initState();
    _target = _nav.radarTarget;
    _anim.addListener(_onFrame);
    _ble.addListener(_onBleChanged);
    _nav.addListener(_onNavChanged);
    _resolveTargetDetails();
    if (widget.active) _resume();
  }

  @override
  void didUpdateWidget(covariant RadarScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _resume();
    } else if (!widget.active && oldWidget.active) {
      _pause();
    }
  }

  @override
  void dispose() {
    _pause();
    _ble.removeListener(_onBleChanged);
    _nav.removeListener(_onNavChanged);
    _anim.removeListener(_onFrame);
    _anim.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // lifecycle
  // ---------------------------------------------------------------------------

  void _resume() {
    if (_resumed) return;
    _resumed = true;
    _target = _nav.radarTarget;
    _anim.repeat();
    _ble.acquire();
    _startCompass();
    _startGps();
    _resolveTargetDetails();
  }

  void _pause() {
    if (!_resumed) return;
    _resumed = false;
    _anim.stop();
    _compassSub?.cancel();
    _compassSub = null;
    _gpsSub?.cancel();
    _gpsSub = null;
    _ble.release();
    _rawHeading = null;
  }

  void _onNavChanged() {
    if (!mounted) return;
    final next = _nav.radarTarget;
    if (identical(next, _target)) return;
    setState(() {
      _target = next;
      _autoKey = null;
      _direction.reset();
      _wasNear = false;
    });
    _resolveTargetDetails();
    if (_resumed) _startGps();
  }

  // ---------------------------------------------------------------------------
  // sensors
  // ---------------------------------------------------------------------------

  Future<void> _startCompass() async {
    await _compassSub?.cancel();
    _compassSub = null;

    final available = await _compass.isAvailable();
    if (!mounted || !_resumed) return;

    if (!available) {
      setState(() => _compassAvailable = false);
      return;
    }

    setState(() => _compassAvailable = true);
    _compassSub = _compass.readings.listen(
      (reading) {
        _rawHeading =
            AngleUtils.normalize360(reading.magneticHeading + _declination);
        if (reading.accuracy != _compassAccuracy && mounted) {
          setState(() => _compassAccuracy = reading.accuracy);
        }
      },
      onError: (Object _) {
        if (mounted) setState(() => _compassAvailable = false);
      },
    );
  }

  Future<void> _startGps() async {
    await _gpsSub?.cancel();
    _gpsSub = null;

    if (_target?.hasLocation != true) {
      if (mounted) setState(() => _gpsMessage = null);
      return;
    }

    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) {
          setState(() => _gpsMessage = 'Turn on Location to track by GPS.');
        }
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() => _gpsMessage =
              'Location permission is needed to track by GPS.');
        }
        return;
      }
      if (!mounted || !_resumed) return;

      setState(() => _gpsMessage = null);

      _gpsSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          distanceFilter: 1,
        ),
      ).listen(
        (position) async {
          final first = _position == null;
          if (mounted) setState(() => _position = position);
          if (first) {
            final value = await _compass.declination(
              position.latitude,
              position.longitude,
              position.altitude,
            );
            _declination = value;
          }
        },
        onError: (Object e) {
          if (mounted) {
            setState(() => _gpsMessage = 'GPS signal lost. Trying again...');
          }
        },
      );
    } catch (e) {
      if (mounted) setState(() => _gpsMessage = 'GPS is unavailable.');
    }
  }

  // ---------------------------------------------------------------------------
  // frame + bluetooth updates
  // ---------------------------------------------------------------------------

  void _onFrame() {
    final raw = _rawHeading;
    if (raw != null) {
      _displayHeading = AngleUtils.smoothToward(_displayHeading, raw, 0.22);
    }
  }

  BleDevice? _currentDevice() {
    final target = _target;
    if (target != null) {
      final tagId = target.tagId;
      return tagId == null ? null : _ble.deviceForTagId(tagId);
    }

    // Auto mode: stick with the chosen tag while it is still around.
    final existing = _ble.deviceByKey(_autoKey);
    if (existing != null && !existing.isOutOfRange(DateTime.now())) {
      return existing;
    }
    final strongest = _ble.strongestTag;
    _autoKey = strongest?.key;
    return strongest;
  }

  void _onBleChanged() {
    if (!mounted || !_resumed) return;

    final now = DateTime.now();
    final device = _currentDevice();

    if (device != null && !device.isOutOfRange(now)) {
      // Feed the direction estimator once per new advertisement.
      if (_compassAvailable &&
          _rawHeading != null &&
          device.lastSeen != _lastFedSeen) {
        _lastFedSeen = device.lastSeen;
        _direction.add(_displayHeading, device.smoothedRssi, now);
      }

      // Little buzz when the tag first becomes "Near".
      final near = device.level == ProximityLevel.near;
      if (near && !_wasNear) HapticFeedback.mediumImpact();
      _wasNear = near;

      if (device.tagId != _infoTagId) _loadInfo(device.tagId);
    } else {
      _wasNear = false;
    }

    setState(() {});
  }

  Future<void> _loadInfo(String? tagId) async {
    _infoTagId = tagId;
    if (tagId == null) {
      _info = null;
      return;
    }
    _info = TagDirectory.instance.cached(tagId);
    final info = await TagDirectory.instance.resolve(tagId);
    if (mounted && _infoTagId == tagId) setState(() => _info = info);
  }

  /// A lost-pet report carries the pet id; look up the pet's Bluetooth tag id
  /// (and photo) so the radar can switch to Bluetooth when we get close.
  Future<void> _resolveTargetDetails() async {
    final target = _target;
    if (target == null) return;

    if (target.tagId != null) {
      _loadInfo(target.tagId);
      return;
    }
    final petId = target.petId;
    if (petId == null) return;

    try {
      final pet = await _petService.getPetById(petId);
      if (!mounted || pet == null || !identical(_target, target)) return;
      setState(() {
        _target = target.copyWith(
          tagId: pet.tagId,
          photoBase64: target.photoBase64 ?? pet.photoBase64,
        );
      });
      _loadInfo(pet.tagId);
    } catch (_) {
      // Offline: GPS tracking still works.
    }
  }

  // ---------------------------------------------------------------------------
  // target picker / actions
  // ---------------------------------------------------------------------------

  Future<void> _chooseTarget() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          minChildSize: 0.35,
          maxChildSize: 0.9,
          builder: (context, controller) {
            final tags = _ble.tags;
            return ListView(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              children: [
                const Text(
                  'Choose what to track',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.auto_awesome),
                  title: const Text('Automatic'),
                  subtitle: const Text('Follow the strongest pet tag nearby'),
                  selected: _target == null,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _nav.setRadarTarget(null);
                  },
                ),
                if (tags.isNotEmpty) ...[
                  const SectionHeader('Pet tags in range'),
                  ...tags.map(
                    (d) => ListTile(
                      leading: const Icon(Icons.bluetooth),
                      title: Text(d.displayName),
                      subtitle: Text('${d.level.label} • ${d.rssi} dBm'),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        final info =
                            d.tagId == null ? null : TagDirectory.instance.cached(d.tagId!);
                        final pet = info?.pet;
                        _nav.setRadarTarget(
                          pet != null
                              ? RadarTarget.fromPet(pet).copyWith(tagId: d.tagId)
                              : RadarTarget(petName: d.displayName, tagId: d.tagId),
                        );
                      },
                    ),
                  ),
                ],
                const SectionHeader('Lost pet reports (GPS)'),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _petService.getLostPetLocations(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final reports = snapshot.data ?? const [];
                    if (snapshot.hasError || reports.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          snapshot.hasError
                              ? 'Could not load lost pet reports.'
                              : 'No active lost pet reports.',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      );
                    }
                    return Column(
                      children: reports
                          .where((r) => r['latitude'] is num && r['longitude'] is num)
                          .map(
                            (r) => ListTile(
                              leading: PetAvatar(
                                photoBase64: r['photoBase64']?.toString(),
                                size: 40,
                              ),
                              title: Text((r['petname'] ?? 'Lost Pet').toString()),
                              subtitle: Text((r['breed'] ?? 'Unknown').toString()),
                              onTap: () {
                                Navigator.pop(sheetContext);
                                _nav.setRadarTarget(RadarTarget.fromReport(r));
                              },
                            ),
                          )
                          .toList(),
                    );
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _contactOwner(String email, String petName) async {
    final subject = Uri.encodeComponent('BarkBeacon: I found $petName');
    final uri = Uri.parse('mailto:$email?subject=$subject');
    try {
      final ok = await launchUrl(uri);
      if (!ok && mounted) showAppSnack(context, 'No email app found. Owner email: $email');
    } catch (_) {
      if (mounted) showAppSnack(context, 'No email app found. Owner email: $email');
    }
  }

  // ---------------------------------------------------------------------------
  // build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = BarkPalette.of(context);
    final now = DateTime.now();

    final target = _target;
    final device = _currentDevice();
    final bleActive = device != null && !device.isOutOfRange(now);

    // --- GPS numbers -------------------------------------------------------
    double? gpsDistance;
    double? gpsBearing;
    final position = _position;
    if (target != null && target.hasLocation && position != null) {
      gpsDistance = Geolocator.distanceBetween(
        position.latitude,
        position.longitude,
        target.latitude!,
        target.longitude!,
      );
      gpsBearing = AngleUtils.normalize360(
        Geolocator.bearingBetween(
          position.latitude,
          position.longitude,
          target.latitude!,
          target.longitude!,
        ),
      );
    }

    // --- choose the best source ----------------------------------------------
    _RadarMode mode;
    double? distance;
    double? bearing;
    double confidence = 0;
    Color blipColor = palette.radarGlow;

    if (bleActive) {
      mode = _RadarMode.bluetooth;
      distance = device.distanceMeters;
      bearing = _compassAvailable ? _direction.bestHeading(now) : null;
      confidence = _direction.confidence(now);
      blipColor = _levelColor(palette, device.level);
    } else if (gpsDistance != null) {
      mode = _RadarMode.gps;
      distance = gpsDistance;
      bearing = gpsBearing;
      confidence = 1;
      blipColor = AppColors.accentAmber;
    } else if (device != null) {
      mode = _RadarMode.outOfRange;
    } else {
      mode = _RadarMode.searching;
    }

    final range = RadarLogic.rangeFor(distance);
    final pet = _info?.pet;
    final name = target?.petName ?? pet?.name ?? device?.displayName ?? 'Pet tag';
    final photo = target?.photoBase64 ?? pet?.photoBase64;
    final ownerName = target?.ownerName ?? (pet?.ownerName.isEmpty == false ? pet!.ownerName : null);
    final ownerEmail = target?.ownerEmail ?? (pet?.ownerEmail.isEmpty == false ? pet!.ownerEmail : null);
    final readiness = _ble.readiness;

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Pet Radar', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'Choose target',
            onPressed: _chooseTarget,
            icon: const Icon(Icons.track_changes),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          // --- radar -------------------------------------------------------
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: AspectRatio(
                aspectRatio: 1,
                child: AnimatedBuilder(
                  animation: _anim,
                  builder: (context, _) => CustomPaint(
                    painter: RadarPainter(
                      heading: _compassAvailable ? _displayHeading : 0,
                      sweep: _anim.value,
                      rangeMeters: range,
                      palette: palette,
                      blipColor: blipColor,
                      distanceMeters: distance,
                      bearing: bearing,
                      directionConfidence: confidence,
                      hasCompass: _compassAvailable,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              _compassAvailable
                  ? 'Heading ${_displayHeading.round()}° ${AngleUtils.cardinal(_displayHeading)}'
                  : 'Compass not available on this device',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 14),

          // --- status ------------------------------------------------------
          _statusCard(
            context,
            mode: mode,
            device: device,
            distance: distance,
            bearing: bearing,
            confidence: confidence,
            name: name,
          ),
          const SizedBox(height: 12),

          // --- warnings ----------------------------------------------------
          if (readiness != BleReadiness.ready && mode != _RadarMode.gps)
            _notice(
              icon: Icons.bluetooth_disabled,
              color: palette.warning,
              title: readiness.title,
              message: readiness.message,
              actionLabel: readiness == BleReadiness.permissionBlocked
                  ? 'Open app settings'
                  : readiness == BleReadiness.locationServiceOff
                      ? 'Open location settings'
                      : 'Try again',
              onAction: readiness == BleReadiness.permissionBlocked
                  ? BlePermissions.openAppSettingsPage
                  : readiness == BleReadiness.locationServiceOff
                      ? BlePermissions.openLocationSettingsPage
                      : _ble.retry,
            ),
          if (_gpsMessage != null)
            _notice(
              icon: Icons.gps_off,
              color: palette.warning,
              title: 'GPS',
              message: _gpsMessage!,
            ),
          if (!_compassAvailable)
            _notice(
              icon: Icons.explore_off,
              color: palette.warning,
              title: 'Compass unavailable',
              message: 'This phone has no compass sensor (or it is blocked), '
                  'so the radar stays north-up and Bluetooth direction '
                  'estimates are disabled. Distance still works.',
            )
          else if (_compassAccuracy <= 1)
            _notice(
              icon: Icons.explore,
              color: palette.warning,
              title: 'Calibrate the compass',
              message: 'Wave your phone in a figure-8 motion a few times. '
                  'Keep it away from magnets and metal.',
            ),

          // --- target card -------------------------------------------------
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    PetAvatar(photoBase64: photo, size: 56),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _target == null && device == null
                                ? 'No target yet'
                                : name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 17,
                            ),
                          ),
                          Text(
                            _targetSubtitle(device),
                            style: TextStyle(
                              fontSize: 12.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_info?.isLost == true)
                      StatusPill(label: 'LOST', color: palette.danger, filled: true),
                  ],
                ),
                if (ownerName != null || ownerEmail != null) ...[
                  const Divider(height: 24),
                  Row(
                    children: [
                      Icon(Icons.person_outline, color: scheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ownerName ?? 'Owner',
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            if (ownerEmail != null)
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
                      if (ownerEmail != null)
                        FilledButton.tonal(
                          onPressed: () => _contactOwner(ownerEmail, name),
                          child: const Text('Contact'),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _chooseTarget,
                        icon: const Icon(Icons.track_changes, size: 18),
                        label: const Text('Choose target'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => setState(_direction.reset),
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Reset sweep'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Bluetooth gives distance, not direction. Turn slowly in a full '
            'circle: the radar remembers where the signal was strongest and '
            'shows an estimated direction. GPS bearing is used when the pet\'s '
            'last-seen location is known.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, height: 1.4, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  String _targetSubtitle(BleDevice? device) {
    final target = _target;
    final parts = <String>[];
    final breed = target?.breed ?? _info?.pet?.breed;
    if (breed != null && breed.isNotEmpty) parts.add(breed);
    final tagId = target?.tagId ?? device?.tagId;
    if (tagId != null) parts.add('Tag $tagId');
    if (target == null && device == null) {
      return 'Scanning for any BarkBeacon tag...';
    }
    return parts.isEmpty ? 'Tracking' : parts.join(' • ');
  }

  Color _levelColor(BarkPalette palette, ProximityLevel level) {
    switch (level) {
      case ProximityLevel.near:
        return palette.success;
      case ProximityLevel.medium:
        return palette.warning;
      case ProximityLevel.far:
        return palette.danger;
    }
  }

  Widget _statusCard(
    BuildContext context, {
    required _RadarMode mode,
    required BleDevice? device,
    required double? distance,
    required double? bearing,
    required double confidence,
    required String name,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final palette = BarkPalette.of(context);

    String statusLabel;
    Color statusColor;
    IconData statusIcon;
    switch (mode) {
      case _RadarMode.bluetooth:
        statusLabel = 'Nearby';
        statusColor = palette.success;
        statusIcon = Icons.bluetooth_connected;
        break;
      case _RadarMode.gps:
        statusLabel = 'GPS tracking';
        statusColor = AppColors.accentAmber;
        statusIcon = Icons.gps_fixed;
        break;
      case _RadarMode.outOfRange:
        statusLabel = 'Out of range';
        statusColor = palette.danger;
        statusIcon = Icons.signal_wifi_off;
        break;
      case _RadarMode.searching:
        statusLabel = 'Searching';
        statusColor = scheme.primary;
        statusIcon = Icons.search;
        break;
    }

    // guidance sentence
    String guidance;
    switch (mode) {
      case _RadarMode.bluetooth:
        if (bearing != null && _compassAvailable) {
          final rel = RadarLogic.relativeAngle(bearing, _displayHeading);
          guidance = confidence >= 0.35
              ? '${RadarLogic.turnInstruction(rel)}  (estimated)'
              : 'Direction is a rough guess — keep turning slowly.';
        } else if (_compassAvailable) {
          guidance = 'Turn slowly in a full circle to find the direction.';
        } else {
          guidance = 'Walk around and watch whether the signal gets warmer.';
        }
        break;
      case _RadarMode.gps:
        guidance = bearing == null
            ? 'Waiting for compass...'
            : _compassAvailable
                ? RadarLogic.turnInstruction(
                    RadarLogic.relativeAngle(bearing, _displayHeading),
                  )
                : 'Head ${AngleUtils.cardinal(bearing)} (${bearing.round()}°)';
        break;
      case _RadarMode.outOfRange:
        guidance = 'Signal lost. Move around or get closer to the last place it was seen.';
        break;
      case _RadarMode.searching:
        guidance = _target?.hasLocation == true
            ? 'Getting your GPS position...'
            : 'Scanning for the pet tag. Make sure the other phone is in Tag Mode.';
        break;
    }

    final trend = device?.trend ?? SignalTrend.steady;
    final showTrend = mode == _RadarMode.bluetooth && trend != SignalTrend.steady;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              StatusPill(label: statusLabel, color: statusColor, icon: statusIcon, filled: true),
              if (mode == _RadarMode.bluetooth && device != null)
                StatusPill(
                  label: device.level.label,
                  color: _levelColor(palette, device.level),
                  icon: Icons.near_me,
                ),
              if (showTrend)
                StatusPill(
                  label: trend == SignalTrend.warmer ? 'Getting warmer' : 'Getting colder',
                  color: trend == SignalTrend.warmer ? palette.success : palette.danger,
                  icon: trend == SignalTrend.warmer
                      ? Icons.local_fire_department
                      : Icons.ac_unit,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mode == _RadarMode.bluetooth ? 'Estimated distance' : 'Distance',
                      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                    ),
                    Text(
                      mode == _RadarMode.bluetooth && distance != null
                          ? '≈ ${RadarLogic.formatDistance(distance)}'
                          : RadarLogic.formatDistance(distance),
                      style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900),
                    ),
                  ],
                ),
              ),
              if (mode == _RadarMode.bluetooth && device != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    SignalBars(
                      level: signalBars(device.smoothedRssi),
                      color: _levelColor(palette, device.level),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${device.smoothedRssi.round()} dBm',
                      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.navigation_rounded, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  guidance,
                  style: const TextStyle(fontWeight: FontWeight.w700, height: 1.35),
                ),
              ),
            ],
          ),
          if (mode == _RadarMode.bluetooth && bearing != null && confidence > 0) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  'Direction confidence',
                  style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: confidence,
                      minHeight: 6,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _notice({
    required IconData icon,
    required Color color,
    required String title,
    required String message,
    String? actionLabel,
    Future<void> Function()? onAction,
  }) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      borderColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 2),
                    Text(message, style: const TextStyle(fontSize: 12.5, height: 1.35)),
                  ],
                ),
              ),
            ],
          ),
          if (actionLabel != null && onAction != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: onAction, child: Text(actionLabel)),
            ),
        ],
      ),
    );
  }
}
