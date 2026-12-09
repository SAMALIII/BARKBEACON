import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_colors.dart';
import '../services/ble_advertiser.dart';
import '../services/ble_models.dart';
import '../services/ble_service.dart';

/// "Use this phone as a pet tag".
///
/// Turns an Android phone into a real BLE beacon that broadcasts a
/// BarkBeacon advertisement. Put this phone near / on the "pet" and scan for
/// it with the other phone. This is how the Bluetooth feature is tested
/// without buying a hardware tag.
class PetTagScreen extends StatefulWidget {
  const PetTagScreen({super.key});

  @override
  State<PetTagScreen> createState() => _PetTagScreenState();
}

class _PetTagScreenState extends State<PetTagScreen>
    with SingleTickerProviderStateMixin {
  final BleAdvertiser _advertiser = BleAdvertiser.instance;

  final TextEditingController _tagController = TextEditingController(
    text: '1234',
  );
  final TextEditingController _nameController = TextEditingController(
    text: 'Buddy',
  );

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  bool _supported = true;
  bool _checking = true;
  bool _advertising = false;
  bool _busy = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final supported = await _advertiser.isSupported();
    final advertising = await _advertiser.isAdvertising();
    if (!mounted) return;
    setState(() {
      _supported = supported;
      _advertising = advertising;
      _checking = false;
    });
    if (advertising) _pulse.repeat();
  }

  @override
  void dispose() {
    // Do not leave a forgotten beacon running in the background.
    if (_advertising) _advertiser.stop();
    _pulse.dispose();
    _tagController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _setMessage(String text, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = text;
      _messageIsError = error;
    });
  }

  Future<void> _toggle() async {
    if (_busy) return;
    setState(() => _busy = true);

    try {
      if (_advertising) {
        await _advertiser.stop();
        _pulse.stop();
        _pulse.value = 0;
        if (mounted) setState(() => _advertising = false);
        _setMessage('Broadcast stopped.');
        return;
      }

      final tagId = _tagController.text.trim().toLowerCase();
      if (!BarkTagProtocol.isValidTagId(tagId)) {
        _setMessage(
          'Tag ID must be exactly 4 digits / letters A-F '
          '(for example 1234 or 07AF).',
          error: true,
        );
        return;
      }

      final result = await _advertiser.start(
        tagId: tagId,
        petName: _nameController.text.trim(),
      );

      switch (result) {
        case AdvertiseResult.started:
          if (mounted) setState(() => _advertising = true);
          _pulse.repeat();
          _setMessage(
            'Broadcasting as ${BarkTagProtocol.displayName(tagId)}. '
            'Keep this screen open and scan from the other phone.',
          );
          break;
        case AdvertiseResult.bluetoothOff:
          _setMessage('Bluetooth is turned off.', error: true);
          if (mounted) _askToEnableBluetooth();
          break;
        case AdvertiseResult.permissionDenied:
          _setMessage(
            'Bluetooth permission was denied. Allow "Nearby devices" and '
            'try again.',
            error: true,
          );
          break;
        case AdvertiseResult.permissionPermanentlyDenied:
          _setMessage(
            'Permission is blocked. Open app settings and allow '
            '"Nearby devices".',
            error: true,
          );
          break;
        case AdvertiseResult.unsupported:
          setState(() => _supported = false);
          _setMessage(
            'This phone cannot broadcast Bluetooth LE advertisements.',
            error: true,
          );
          break;
        case AdvertiseResult.failed:
          _setMessage(
            'Could not start broadcasting'
            '${_advertiser.lastError == null ? '' : ': ${_advertiser.lastError}'}',
            error: true,
          );
          break;
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _askToEnableBluetooth() async {
    final enable = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Turn on Bluetooth?'),
        content: const Text(
          'Bluetooth must be on so this phone can act as a pet tag.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Turn on'),
          ),
        ],
      ),
    );
    if (enable == true) {
      await BleService.instance.turnOnBluetooth();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Pet Tag Mode',
          style: TextStyle(color: AppColors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppColors.primaryNavy,
        iconTheme: const IconThemeData(color: AppColors.white),
      ),
      body: _checking
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  _beaconVisual(),
                  const SizedBox(height: 20),
                  if (!_supported) _unsupportedCard(),
                  if (_supported) ...[
                    _form(),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _advertising
                              ? const Color(0xFFDC2626)
                              : AppColors.secondaryBlue,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _busy ? null : _toggle,
                        icon: Icon(
                          _advertising
                              ? Icons.stop_circle_outlined
                              : Icons.sensors,
                        ),
                        label: Text(
                          _advertising
                              ? 'Stop broadcasting'
                              : 'Start broadcasting',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (_message != null) ...[
                    const SizedBox(height: 14),
                    _messageCard(),
                  ],
                  const SizedBox(height: 18),
                  _howToCard(),
                ],
              ),
            ),
    );
  }

  Widget _beaconVisual() {
    return SizedBox(
      height: 170,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) {
          final t = _pulse.value;
          return Stack(
            alignment: Alignment.center,
            children: [
              if (_advertising)
                for (final shift in [0.0, 0.5])
                  Builder(
                    builder: (context) {
                      final p = (t + shift) % 1.0;
                      return Container(
                        width: 90 + 80 * p,
                        height: 90 + 80 * p,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.secondaryBlue.withValues(
                              alpha: 0.6 * (1 - p),
                            ),
                            width: 3,
                          ),
                        ),
                      );
                    },
                  ),
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _advertising
                      ? AppColors.secondaryBlue
                      : AppColors.primaryNavy.withValues(alpha: 0.15),
                ),
                child: Icon(
                  Icons.pets,
                  size: 46,
                  color: _advertising ? Colors.white : AppColors.primaryNavy,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _form() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        children: [
          TextField(
            controller: _nameController,
            enabled: !_advertising,
            inputFormatters: [LengthLimitingTextInputFormatter(18)],
            decoration: const InputDecoration(
              labelText: 'Pet name',
              prefixIcon: Icon(Icons.pets),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _tagController,
            enabled: !_advertising,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              LengthLimitingTextInputFormatter(4),
              FilteringTextInputFormatter.allow(RegExp(r'[0-9a-fA-F]')),
            ],
            decoration: const InputDecoration(
              labelText: 'Tag ID (4 digits / A-F)',
              prefixIcon: Icon(Icons.tag),
              border: OutlineInputBorder(),
              helperText: 'Shown on the scanner as BarkTag_<ID>',
            ),
          ),
        ],
      ),
    );
  }

  Widget _messageCard() {
    final color = _messageIsError
        ? const Color(0xFFDC2626)
        : AppColors.secondaryBlue;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          Icon(
            _messageIsError ? Icons.error_outline : Icons.check_circle_outline,
            color: color,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _message!,
              style: const TextStyle(color: AppColors.primaryNavy),
            ),
          ),
        ],
      ),
    );
  }

  Widget _unsupportedCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(15),
      ),
      child: const Text(
        'This phone cannot broadcast Bluetooth LE advertisements (some '
        'older or budget Android phones, and iPhones, cannot). Use a '
        'different Android phone as the pet tag - this phone can still '
        'scan.',
        style: TextStyle(color: AppColors.primaryNavy),
      ),
    );
  }

  Widget _howToCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(15),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'How to test',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: AppColors.primaryNavy,
              fontSize: 16,
            ),
          ),
          SizedBox(height: 8),
          Text(
            '1. Phone B (this one): press Start broadcasting and keep the '
            'screen on.\n'
            '2. Phone A: open Bluetooth Scanner - "BarkTag" appears with '
            'its signal strength.\n'
            '3. Tap the tag to open the Radar, then walk away / towards '
            'phone B and watch Near, Medium and Far change.\n'
            '4. Turn slowly on the spot to let the radar find the direction.',
            style: TextStyle(color: AppColors.primaryNavy, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
