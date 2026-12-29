import 'dart:async';

import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:koda/data/network.dart';

void main() {
  test('starts as online when the system never answers', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    ConnectivityPlatform.instance = _SilentConnectivity();
    final network = Network();
    await network.start().timeout(const Duration(seconds: 5));
    expect(network.offline, isFalse);
    expect(network.mobileData, isFalse);
    network.dispose();
  });
}

class _SilentConnectivity extends ConnectivityPlatform {
  @override
  Future<List<ConnectivityResult>> checkConnectivity() =>
      Completer<Never>().future;

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream.empty();
}
