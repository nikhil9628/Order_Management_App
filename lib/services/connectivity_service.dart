import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Tracks whether the app should currently treat itself as "online".
///
/// This is real device connectivity AND-ed with a manual override, so a
/// reviewer can flip "Simulate Offline Mode" in Settings and get
/// deterministic offline behavior instead of having to actually disable
/// their network / find a dead zone.
class ConnectivityService extends ChangeNotifier {
  final Connectivity _connectivity;
  bool _deviceOnline = true;
  bool _manualOfflineOverride = false;
  StreamSubscription<List<ConnectivityResult>>? _sub;

  ConnectivityService({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity() {
    _init();
  }

  bool get isOnline => _deviceOnline && !_manualOfflineOverride;
  bool get manualOfflineOverride => _manualOfflineOverride;

  Future<void> _init() async {
    try {
      final result = await _connectivity.checkConnectivity();
      _deviceOnline = !result.contains(ConnectivityResult.none);
    } catch (_) {
      // Platform channel unavailable (e.g. running in a plain unit test) —
      // default to online and rely on the manual override for demos.
      _deviceOnline = true;
    }
    try {
      _sub = _connectivity.onConnectivityChanged.listen((result) {
        final wasOnline = isOnline;
        _deviceOnline = !result.contains(ConnectivityResult.none);
        if (isOnline != wasOnline) notifyListeners();
      });
    } catch (_) {
      // no-op outside a real Flutter host
    }
    notifyListeners();
  }

  void setManualOfflineOverride(bool offline) {
    final wasOnline = isOnline;
    _manualOfflineOverride = offline;
    if (isOnline != wasOnline) notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
