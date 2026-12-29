import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Whether the device is online, and whether that costs mobile data.
class Network extends ChangeNotifier {
  Network() : _connectivity = Connectivity();

  /// For tests: a connection that never changes by itself.
  Network.fixed(List<ConnectivityResult> results) : _connectivity = null {
    update(results);
  }

  final Connectivity? _connectivity;
  StreamSubscription<List<ConnectivityResult>>? _changes;
  bool _offline = false;
  bool _mobileData = false;

  bool get offline => _offline;

  /// True on a mobile connection without Wi-Fi or a cable.
  bool get mobileData => _mobileData;

  Future<void> start() async {
    final connectivity = _connectivity;
    if (connectivity == null) return;
    _changes = connectivity.onConnectivityChanged.listen(update);
    try {
      // On Linux the answer can stay away forever, and Koda waits for this
      // before it opens.
      update(
        await connectivity.checkConnectivity().timeout(
          const Duration(seconds: 2),
        ),
      );
    } on Exception {
      // Unknown: carry on as if online, and let requests fail by themselves.
    }
  }

  @visibleForTesting
  void update(List<ConnectivityResult> results) {
    final offline =
        results.isEmpty || results.every((r) => r == ConnectivityResult.none);
    final mobileData =
        results.contains(ConnectivityResult.mobile) &&
        !results.contains(ConnectivityResult.wifi) &&
        !results.contains(ConnectivityResult.ethernet);
    if (offline == _offline && mobileData == _mobileData) return;
    _offline = offline;
    _mobileData = mobileData;
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    super.dispose();
  }
}
