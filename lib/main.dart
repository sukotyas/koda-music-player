import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'koda.dart';
import 'player/audio_engine.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  prepareAudioEngine();
  final koda = await Koda.open(await getApplicationSupportDirectory());
  try {
    await koda.connectMediaControls(await getApplicationCacheDirectory());
  } on Exception catch (e) {
    // Koda is still useful without lock screen controls.
    debugPrint('Media controls are unavailable: $e');
  }
  runApp(KodaApp(koda));
  unawaited(koda.library.refresh());
}
