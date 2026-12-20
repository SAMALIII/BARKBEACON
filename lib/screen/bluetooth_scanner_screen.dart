import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../core/proximity.dart';
import '../models/pet.dart';
import '../services/app_nav.dart';
import '../services/ble_permissions.dart';
import '../services/ble_service.dart';
import '../services/tag_directory.dart';
import '../widgets/app_widgets.dart';
import 'tag_mode_screen.dart';

/// Real Bluetooth Low Energy scanner. Shows BarkBeacon pet tags (verified by
/// the BarkBeacon service UUID / tag id) with live signal strength and a
/// Near / Medium / Far estimate. Other BLE devices are listed separately.
class BluetoothScannerScreen extends StatefulWidget {
  const BluetoothScannerScreen({super.key, this.active = true});

  final bool active;

  @override
  State<BluetoothScannerScreen> createState() => _BluetoothScannerScreenState();
}

class _BluetoothScannerScreenState extends State<BluetoothScannerScreen> {
  final BleScanService _service = BleScanService.instance;
  bool _acquired = false;

  @override
  void initState() {
    super.initState();
    if (widget.active) _resume();
  }

  @override
  void didUpdateWidget(covariant BluetoothScannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _resume();
    } else if (!widget.active && oldWidget.active) {
      _pause();
    }
  }

  void _resume() {
    if (_acquired) return;
    _acquired = true;
    _service.acquire();
  }

  void _pause() {
    if (!_acquired) return;
    _acquired = false;
    _service.release();
  }

  @override
  void dispose() {
    _pause();
    super.dispose();
  }

  Color _levelColor(BuildContext context, ProximityLevel level) {
    final palette = BarkPalette.of(context);
    switch (level) {
      case ProximityLevel.near:
        return palette.success;
      case ProximityLevel.medium:
        return palette.warning;
      case ProximityLevel.far:
        return palette.danger;
    }
  }

  void _openRadarFor(BleDevice device, TagInfo? info) {
    RadarTarget target;
    final pet = info?.pet;
    final report = info?.lostReport;

    if (report != null) {
      target = RadarTarget.fromReport(report).copyWith(tagId: device.tagId);
    } else if (pet != null) {
      target = RadarTarget.fromPet(pet).copyWith(tagId: device.tagId);
    } else {
      target = RadarTarget(petName: device.displayName, tagId: device.tagId);
    }
    AppNav.instance.openRadar(target);
  }

  void _showSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final scheme = Theme.of(context).colorScheme;
            final strongest = _service.strongestTag;

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Scanner settings',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Distance calibration',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Signal strength at 1 metre: ${_service.txPowerAt1m} dBm. '
                      'For better distance estimates, hold the tag exactly 1 m '
                      'from this phone and tap Calibrate.',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonal(
                            onPressed: strongest == null
                                ? null
                                : () async {
                                    await _service.calibrateAtOneMetre(strongest);
                                    setSheetState(() {});
                                    if (context.mounted) {
                                      showAppSnack(
                                        context,
                                        'Calibrated: ${_service.txPowerAt1m} dBm at 1 m',
                                      );
                                    }
                                  },
                            child: const Text('Calibrate at 1 m'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton(
                          onPressed: () async {
                            await _service.resetCalibration();
                            setSheetState(() {});
                          },
                          child: const Text('Reset'),
                        ),
                      ],
                    ),
                    if (strongest == null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'A pet tag must be in range to calibrate.',
                          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                        ),
                      ),
                    const Divider(height: 28),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Simulated tag (testing)',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: const Text(
                        'Adds a fake pet tag so you can test the scanner and radar '
                        'on an emulator or without a second phone.',
                        style: TextStyle(fontSize: 12.5),
                      ),
                      value: _service.simulationEnabled,
                      onChanged: (value) {
                        _service.setSimulation(value);
                        setSheetState(() {});
                      },
                    ),
                    if (_service.simulationEnabled) ...[
                      Row(
                        children: [
                          const Text('Cold', style: TextStyle(fontSize: 12)),
                          Expanded(
                            child: Slider(
                              min: -100,
                              max: -40,
                              divisions: 60,
                              label: '${_service.simulatedRssi.round()} dBm',
                              value: _service.simulatedRssi.clamp(-100.0, -40.0).toDouble(),
                              onChanged: (value) {
                                _service.setSimulatedRssi(value);
                                setSheetState(() {});
                              },
                            ),
                          ),
                          const Text('Hot', style: TextStyle(fontSize: 12)),
                        ],
                      ),
                      Center(
                        child: Text(
                          'Simulated signal: ${_service.simulatedRssi.round()} dBm',
                          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text(
          'Bluetooth Scanner',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Scanner settings',
            onPressed: _showSettings,
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _service,
        builder: (context, _) {
          final tags = _service.tags;
          final others = _service.otherDevices;

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              _statusCard(context),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const TagModeScreen()),
                ),
                icon: const Icon(Icons.sensors),
                label: const Text('Use this phone as a pet tag'),
              ),
              const SizedBox(height: 18),
              SectionHeader(
                'Pet tags nearby (${tags.length})',
                trailing: _service.scanning
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
              ),
              if (tags.isEmpty)
                _emptyTags(context)
              else
                ...tags.map(
                  (device) => _TagTile(
                    key: ValueKey(device.key),
                    device: device,
                    levelColor: _levelColor(context, device.level),
                    onTap: (info) => _openRadarFor(device, info),
                  ),
                ),
              const SizedBox(height: 14),
              if (others.isNotEmpty || _service.unnamedCount > 0)
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      leading: const Icon(Icons.bluetooth),
                      title: Text(
                        'Other Bluetooth devices (${others.length})',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: const Text(
                        'Not pet tags',
                        style: TextStyle(fontSize: 12),
                      ),
                      children: [
                        ...others.map(
                          (d) => ListTile(
                            dense: true,
                            leading: const Icon(Icons.bluetooth, size: 20),
                            title: Text(d.name),
                            subtitle: Text('${d.rssi} dBm'),
                            trailing: SignalBars(
                              level: signalBars(d.smoothedRssi),
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                        if (_service.unnamedCount > 0)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '+ ${_service.unnamedCount} unnamed device(s) hidden',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _statusCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = BarkPalette.of(context);
    final readiness = _service.readiness;

    if (readiness != BleReadiness.ready) {
      return AppCard(
        borderColor: palette.warning,
        child: Column(
          children: [
            Icon(Icons.bluetooth_disabled, size: 44, color: palette.warning),
            const SizedBox(height: 10),
            Text(
              readiness.title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            Text(
              readiness.message,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              alignment: WrapAlignment.center,
              children: [
                if (readiness == BleReadiness.permissionBlocked)
                  FilledButton(
                    onPressed: BlePermissions.openAppSettingsPage,
                    child: const Text('Open app settings'),
                  ),
                if (readiness == BleReadiness.locationServiceOff)
                  FilledButton(
                    onPressed: BlePermissions.openLocationSettingsPage,
                    child: const Text('Open location settings'),
                  ),
                if (readiness != BleReadiness.unsupported)
                  OutlinedButton(
                    onPressed: _service.retry,
                    child: Text(
                      readiness == BleReadiness.bluetoothOff
                          ? 'Turn on Bluetooth'
                          : 'Try again',
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    return AppCard(
      child: Row(
        children: [
          PulseRings(
            color: scheme.primary,
            size: 84,
            active: _service.scanning,
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.primary,
              ),
              child: Icon(Icons.bluetooth_searching, color: scheme.onPrimary),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _service.scanning
                      ? 'Scanning for nearby pet tags...'
                      : 'Starting scanner...',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  'Keep Bluetooth on. Move around slowly — signal strength '
                  'updates every second.',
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
      ),
    );
  }

  Widget _emptyTags(BuildContext context) {
    if (_service.readiness != BleReadiness.ready) return const SizedBox.shrink();
    return EmptyState(
      icon: Icons.pets,
      title: 'No pet tags found yet',
      message: 'Make sure the tag is switched on and within about 10 m. '
          'To test with a second Android phone, open Tag Mode there and tap '
          'Start broadcasting.',
    );
  }
}

/// One pet tag row. Looks up the pet that owns the tag id (once).
class _TagTile extends StatefulWidget {
  const _TagTile({
    super.key,
    required this.device,
    required this.levelColor,
    required this.onTap,
  });

  final BleDevice device;
  final Color levelColor;
  final void Function(TagInfo? info) onTap;

  @override
  State<_TagTile> createState() => _TagTileState();
}

class _TagTileState extends State<_TagTile> {
  TagInfo? _info;

  @override
  void initState() {
    super.initState();
    final tagId = widget.device.tagId;
    if (tagId != null) {
      _info = TagDirectory.instance.cached(tagId);
      TagDirectory.instance.resolve(tagId).then((info) {
        if (mounted) setState(() => _info = info);
      });
    }
  }

  String _trendText(SignalTrend trend) {
    switch (trend) {
      case SignalTrend.warmer:
        return 'Getting warmer';
      case SignalTrend.colder:
        return 'Getting colder';
      case SignalTrend.steady:
        return 'Steady';
    }
  }

  IconData _trendIcon(SignalTrend trend) {
    switch (trend) {
      case SignalTrend.warmer:
        return Icons.trending_up;
      case SignalTrend.colder:
        return Icons.trending_down;
      case SignalTrend.steady:
        return Icons.trending_flat;
    }
  }

  @override
  Widget build(BuildContext context) {
    final device = widget.device;
    final scheme = Theme.of(context).colorScheme;
    final palette = BarkPalette.of(context);
    final now = DateTime.now();
    final gone = device.isOutOfRange(now);
    final pet = _info?.pet;
    final isLost = _info?.isLost ?? false;

    final title = pet?.name ?? device.displayName;
    final distance = device.distanceMeters < 10
        ? device.distanceMeters.toStringAsFixed(1)
        : device.distanceMeters.round().toString();

    return Opacity(
      opacity: gone ? 0.5 : 1,
      child: AppCard(
        margin: const EdgeInsets.only(bottom: 10),
        onTap: () => widget.onTap(_info),
        child: Row(
          children: [
            pet != null
                ? PetAvatar(photoBase64: pet.photoBase64, size: 52)
                : CircleAvatar(
                    radius: 26,
                    backgroundColor: scheme.primary.withValues(alpha: 0.12),
                    child: Icon(Icons.bluetooth, color: scheme.primary),
                  ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      if (isLost) ...[
                        const SizedBox(width: 6),
                        StatusPill(
                          label: 'LOST',
                          color: palette.danger,
                          filled: true,
                        ),
                      ],
                      if (device.simulated) ...[
                        const SizedBox(width: 6),
                        const StatusPill(
                          label: 'SIM',
                          color: AppColors.accentAmber,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    pet != null
                        ? 'Tag ${device.tagId} • ${pet.breed.isEmpty ? 'Registered pet' : pet.breed}'
                        : device.tagId != null
                            ? 'Tag ${device.tagId} • not registered'
                            : 'Compatible beacon',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (gone)
                        StatusPill(
                          label: 'Out of range',
                          color: scheme.outline,
                          icon: Icons.signal_wifi_off,
                        )
                      else
                        StatusPill(
                          label: device.level.label,
                          color: widget.levelColor,
                          icon: Icons.near_me,
                          filled: true,
                        ),
                      Text(
                        '${device.rssi} dBm • ≈ $distance m',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  if (!gone) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(_trendIcon(device.trend), size: 15, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 4),
                        Text(
                          _trendText(device.trend),
                          style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                SignalBars(
                  level: gone ? 0 : signalBars(device.smoothedRssi),
                  color: widget.levelColor,
                ),
                const SizedBox(height: 8),
                Icon(Icons.radar, color: scheme.primary),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
