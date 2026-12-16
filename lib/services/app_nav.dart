import 'package:flutter/foundation.dart';

import '../models/pet.dart';

/// Tab indexes of the main shell.
class AppTab {
  AppTab._();
  static const int home = 0;
  static const int map = 1;
  static const int scanner = 2;
  static const int radar = 3;
  static const int profile = 4;
}

/// Lets any screen switch tabs or aim the Radar without needing a reference
/// to the shell widget.
class AppNav extends ChangeNotifier {
  AppNav._();
  static final AppNav instance = AppNav._();

  int _tab = AppTab.home;
  RadarTarget? _radarTarget;

  int get tab => _tab;
  RadarTarget? get radarTarget => _radarTarget;

  void goTo(int tab) {
    if (_tab == tab) return;
    _tab = tab;
    notifyListeners();
  }

  /// Show the Radar tab, pointing at [target] (null = auto-pick strongest tag).
  void openRadar([RadarTarget? target]) {
    _radarTarget = target;
    _tab = AppTab.radar;
    notifyListeners();
  }

  /// Change the radar target without switching tab.
  void setRadarTarget(RadarTarget? target) {
    _radarTarget = target;
    notifyListeners();
  }
}
