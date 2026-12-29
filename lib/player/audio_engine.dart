import 'dart:io';

import 'package:just_audio_media_kit/just_audio_media_kit.dart';

/// Must run before the first player is made.
///
/// just_audio plays through the system's own audio engine, but has none for
/// Linux. There, the mpv library does the work.
void prepareAudioEngine() {
  if (!Platform.isLinux) return;
  JustAudioMediaKit.title = 'Koda';
  JustAudioMediaKit.ensureInitialized();
}
