import 'package:flutter/material.dart';

import '../services/ble_models.dart';
import '../services/ble_service.dart';
import 'ble_test_screen.dart';
import 'home_screen.dart';
import 'map_screen.dart';
import 'pet_tag_screen.dart';
import 'profile_screen.dart';
import 'radar_screen.dart';

/// Real Bluetooth Low Energy scanner.
///
/// Lists nearby BarkBeacon pet tags (recognised from their advertisement),
/// shows live RSSI + Near / Medium / Far, and opens the radar for a tag.
class BluetoothScannerScreen extends StatefulWidget {
  const BluetoothScannerScreen({super.key});

  static const Color primaryBlue = Color(0xFF4169E1);
  static const Color lightBlue = Color(0xFFEAF4FF);

  @override
  State<BluetoothScannerScreen> createState() => _BluetoothScannerScreenState();
}

class _BluetoothScannerScreenState extends State<BluetoothScannerScreen>
    with WidgetsBindingObserver {
  final BleService _ble = BleService.instance;

  static const Color primaryBlue = BluetoothScannerScreen.primaryBlue;
  static const Color lightBlue = BluetoothScannerScreen.lightBlue;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ble.acquire();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ble.release();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The user may come back from Settings after granting a permission.
    if (state == AppLifecycleState.resumed &&
        _ble.readiness != BleReadiness.ready) {
      _ble.startScan();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: Colors.black,
        centerTitle: true,
        title: const Text(
          'Bluetooth Scanner',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Bluetooth test evidence',
            icon: const Icon(Icons.science_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BleTestScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Rescan',
            icon: const Icon(Icons.refresh),
            onPressed: () => _ble.rescan(),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListenableBuilder(
                listenable: _ble,
                builder: (context, _) => _buildBody(context),
              ),
            ),
            const _ScannerBottomBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final tags = _ble.barkTags;
    final others = _ble.otherDevices;

    return RefreshIndicator(
      onRefresh: () => _ble.rescan(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          Center(child: _ScanIcon(active: _ble.isScanning)),
          const SizedBox(height: 22),
          _statusCard(tags.length),
          const SizedBox(height: 14),
          _usePhoneAsTagCard(),
          const SizedBox(height: 22),
          const Text(
            'Nearby Pet Tags',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          if (tags.isEmpty) _emptyTags(),
          for (final tag in tags) _tagCard(context, tag),
          const SizedBox(height: 10),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeColor: primaryBlue,
            title: const Text('Show all Bluetooth devices'),
            subtitle: const Text(
              'For testing - other devices cannot be identified as pets.',
              style: TextStyle(fontSize: 12),
            ),
            value: _ble.showAllDevices,
            onChanged: (v) => _ble.showAllDevices = v,
          ),
          if (_ble.showAllDevices) ...[
            const SizedBox(height: 6),
            if (others.isEmpty)
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text('No other Bluetooth devices heard yet.'),
              ),
            for (final d in others) _otherCard(d),
          ],
          const SizedBox(height: 12),
          const _TagLimitNote(),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------
  // Status / errors
  // -------------------------------------------------------------------

  Widget _statusCard(int tagCount) {
    switch (_ble.readiness) {
      case BleReadiness.ready:
        final message =
            _ble.lastError ??
            (_ble.isScanning
                ? (tagCount == 0
                      ? 'Keep Bluetooth on and walk around slowly.'
                      : '$tagCount pet tag${tagCount == 1 ? '' : 's'} in range.')
                : 'Scanning is paused.');
        return _banner(
          icon: Icons.bluetooth,
          title: _ble.isScanning
              ? 'Scanning for nearby pet tags...'
              : 'Not scanning',
          message: message,
          actionLabel: _ble.isScanning ? null : 'Start',
          onAction: () => _ble.startScan(),
        );
      case BleReadiness.bluetoothOff:
        return _banner(
          icon: Icons.bluetooth_disabled,
          title: 'Bluetooth is turned off',
          message: 'Turn Bluetooth on to find pet tags.',
          actionLabel: 'Turn on',
          onAction: () => _ble.turnOnBluetooth(),
          warning: true,
        );
      case BleReadiness.permissionDenied:
        return _banner(
          icon: Icons.lock_outline,
          title: 'Bluetooth permission needed',
          message:
              'Allow "Nearby devices" and "Location" so BarkBeacon '
              'can scan for pet tags.',
          actionLabel: 'Allow',
          onAction: () => _ble.startScan(),
          warning: true,
        );
      case BleReadiness.permissionPermanentlyDenied:
        return _banner(
          icon: Icons.lock_outline,
          title: 'Permission blocked',
          message:
              'Open the app settings and allow "Nearby devices" and '
              '"Location".',
          actionLabel: 'Settings',
          onAction: () => _ble.openAppPermissionSettings(),
          warning: true,
        );
      case BleReadiness.locationOff:
        return _banner(
          icon: Icons.location_off,
          title: 'Location is turned off',
          message:
              'Android only reports Bluetooth devices while the '
              'Location switch is ON.',
          actionLabel: 'Open',
          onAction: () => _ble.openLocationSettings(),
          warning: true,
        );
      case BleReadiness.unsupported:
        return _banner(
          icon: Icons.error_outline,
          title: 'Bluetooth LE not supported',
          message: 'This device cannot scan for Bluetooth Low Energy tags.',
          warning: true,
        );
    }
  }

  Widget _banner({
    required IconData icon,
    required String title,
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
    bool warning = false,
  }) {
    final color = warning ? const Color(0xFFD97706) : primaryBlue;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: warning ? const Color(0xFFFFF7E6) : lightBlue,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: warning ? const Color(0xFFF5C26B) : const Color(0xFF8CB4E8),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ],
            ),
          ),
          if (actionLabel != null)
            TextButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }

  Widget _usePhoneAsTagCard() {
    return InkWell(
      borderRadius: BorderRadius.circular(15),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const PetTagScreen()),
      ),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: const Color(0xFF8CB4E8)),
        ),
        child: const Row(
          children: [
            Icon(Icons.pets, color: primaryBlue),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Use this phone as a pet tag',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 3),
                  Text(
                    'Testing: broadcast a BarkBeacon tag from a second '
                    'Android phone.',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }

  Widget _emptyTags() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: const Text(
        'No BarkBeacon tags found yet.\n\n'
        'On a second Android phone open Scanner > "Use this phone as a pet '
        'tag" and press Start broadcasting.',
        style: TextStyle(color: Colors.black54),
      ),
    );
  }

  // -------------------------------------------------------------------
  // Cards
  // -------------------------------------------------------------------

  Widget _tagCard(BuildContext context, BeaconSighting tag) {
    final lost = _ble.isLost(tag);
    final level = tag.proximity;
    final color = lost ? Colors.grey : level.color;
    final tagName = BarkTagProtocol.displayName(tag.tagId!);

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: lost ? Colors.grey.shade300 : color,
          width: 1.4,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Icon(Icons.pets, color: color),
        ),
        title: Text(
          tag.title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          lost
              ? '$tagName  -  signal lost'
              : '$tagName\n'
                    '${tag.smoothedRssi.toStringAsFixed(0)} dBm  -  '
                    '~${tag.distanceMeters.toStringAsFixed(1)} m',
        ),
        isThreeLine: !lost,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _signalBars(lost ? 0 : level.bars, color),
            const SizedBox(height: 4),
            Text(
              lost ? 'LOST' : level.label.toUpperCase(),
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ],
        ),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => RadarScreen(petName: tag.petName, tagId: tag.tagId),
          ),
        ),
      ),
    );
  }

  Widget _otherCard(BeaconSighting d) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(14),
      ),
      child: ListTile(
        dense: true,
        leading: const Icon(Icons.bluetooth, color: Colors.blueGrey),
        title: Text(d.displayName),
        subtitle: Text(d.remoteId, style: const TextStyle(fontSize: 11)),
        trailing: Text(
          '${d.smoothedRssi.toStringAsFixed(0)} dBm',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  Widget _signalBars(int active, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(3, (i) {
        return Container(
          width: 5,
          height: 8.0 + i * 5,
          margin: const EdgeInsets.only(left: 2),
          decoration: BoxDecoration(
            color: i < active ? color : Colors.grey.shade300,
            borderRadius: BorderRadius.circular(2),
          ),
        );
      }),
    );
  }
}

/// Animated icon: pulses while the scanner is running.
class _ScanIcon extends StatefulWidget {
  const _ScanIcon({required this.active});

  final bool active;

  @override
  State<_ScanIcon> createState() => _ScanIconState();
}

class _ScanIconState extends State<_ScanIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 130,
      height: 130,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = widget.active ? _controller.value : 0.0;
          return Stack(
            alignment: Alignment.center,
            children: [
              if (widget.active)
                Container(
                  width: 90 + 40 * t,
                  height: 90 + 40 * t,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: BluetoothScannerScreen.primaryBlue.withValues(
                        alpha: 0.5 * (1 - t),
                      ),
                      width: 3,
                    ),
                  ),
                ),
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.grey.shade100,
                  border: Border.all(color: Colors.black45),
                ),
                child: Icon(
                  widget.active
                      ? Icons.bluetooth_searching
                      : Icons.bluetooth_disabled,
                  size: 52,
                  color: BluetoothScannerScreen.primaryBlue,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TagLimitNote extends StatelessWidget {
  const _TagLimitNote();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'Bluetooth can only find a pet that wears a BarkBeacon-compatible '
      'broadcasting tag. A phone cannot identify a pet just from nearby '
      'Bluetooth devices.',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 11, color: Colors.black45),
    );
  }
}

class _ScannerBottomBar extends StatelessWidget {
  const _ScannerBottomBar();

  @override
  Widget build(BuildContext context) {
    return BottomNavigationBar(
      currentIndex: 2,
      type: BottomNavigationBarType.fixed,
      selectedItemColor: const Color(0xFF4169E1),
      unselectedItemColor: Colors.blueGrey,
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
        BottomNavigationBarItem(icon: Icon(Icons.map_outlined), label: 'Map'),
        BottomNavigationBarItem(
          icon: Icon(Icons.bluetooth_searching),
          label: 'Scanner',
        ),
        BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profile'),
      ],
      onTap: (index) {
        switch (index) {
          case 0:
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (_) => const HomeScreen()),
              (route) => false,
            );
            break;
          case 1:
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const MapScreen()),
            );
            break;
          case 2:
            break; // already on the scanner
          case 3:
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const ProfileScreen()),
            );
            break;
        }
      },
    );
  }
}
