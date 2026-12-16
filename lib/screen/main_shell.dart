import 'package:flutter/material.dart';

import '../services/app_nav.dart';
import 'bluetooth_scanner_screen.dart';
import 'home_screen.dart';
import 'map_screen.dart';
import 'profile_screen.dart';
import 'radar_screen.dart';

/// Root of the app: one bottom navigation bar shared by
/// Home, Map, Scanner, Radar and Profile.
///
/// Tabs are created the first time they are opened (so Bluetooth / location
/// permission prompts only appear when the user actually opens that feature)
/// and then kept alive. Scanner and Radar are told when they are visible so
/// they can pause Bluetooth, compass and GPS when hidden (saves battery).
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final AppNav _nav = AppNav.instance;
  final Set<int> _visited = {AppTab.home};

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _nav,
      builder: (context, _) {
        final index = _nav.tab;
        _visited.add(index);

        return PopScope(
          canPop: index == AppTab.home,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) _nav.goTo(AppTab.home);
          },
          child: Scaffold(
            body: IndexedStack(
              index: index,
              children: [
                _page(AppTab.home, index, (a) => HomeScreen(active: a)),
                _page(AppTab.map, index, (a) => MapScreen(active: a)),
                _page(
                  AppTab.scanner,
                  index,
                  (a) => BluetoothScannerScreen(active: a),
                ),
                _page(AppTab.radar, index, (a) => RadarScreen(active: a)),
                _page(AppTab.profile, index, (a) => ProfileScreen(active: a)),
              ],
            ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: index,
              onDestinationSelected: _nav.goTo,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.map_outlined),
                  selectedIcon: Icon(Icons.map_rounded),
                  label: 'Map',
                ),
                NavigationDestination(
                  icon: Icon(Icons.bluetooth_searching),
                  selectedIcon: Icon(Icons.bluetooth_connected),
                  label: 'Scanner',
                ),
                NavigationDestination(
                  icon: Icon(Icons.radar_outlined),
                  selectedIcon: Icon(Icons.radar),
                  label: 'Radar',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Profile',
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _page(int tab, int current, Widget Function(bool active) builder) {
    if (!_visited.contains(tab)) return const SizedBox.shrink();
    return builder(tab == current);
  }
}
