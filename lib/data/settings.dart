import 'dart:async';

import 'package:flutter/foundation.dart';

import '../library/listing.dart';
import 'json_file.dart';

class Settings extends ChangeNotifier {
  Settings(this._file);

  /// Empty, so Koda asks for a folder on first launch. A build can come with one:
  /// `flutter build apk --dart-define=KODA_SOURCE_URL=https://example.com/music/`
  static const _builtInUrl = String.fromEnvironment('KODA_SOURCE_URL');

  final JsonFile _file;

  Uri? _sourceUrl;
  bool _wifiOnly = true;
  double _volume = 1;

  /// The folder Koda reads songs from, or null until one is chosen.
  Uri? get sourceUrl => _sourceUrl;
  bool get wifiOnly => _wifiOnly;
  double get volume => _volume;

  Future<void> load() async {
    final json = await _file.read();
    final url = json['sourceUrl'] as String? ?? _builtInUrl;
    _sourceUrl = url.isEmpty ? null : normalizeSourceUrl(url);
    _wifiOnly = json['wifiOnly'] as bool? ?? true;
    _volume = (json['volume'] as num? ?? 1).toDouble().clamp(0, 1);
  }

  set sourceUrl(Uri? value) => _update(() => _sourceUrl = value);
  set wifiOnly(bool value) => _update(() => _wifiOnly = value);
  set volume(double value) => _update(() => _volume = value.clamp(0, 1));

  void _update(VoidCallback change) {
    change();
    notifyListeners();
    unawaited(
      _file.write({
        if (_sourceUrl != null && '$_sourceUrl' != _builtInUrl)
          'sourceUrl': '$_sourceUrl',
        'wifiOnly': _wifiOnly,
        'volume': _volume,
      }),
    );
  }
}
