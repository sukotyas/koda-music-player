import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:path/path.dart' as p;

import '../library/song.dart';
import '../ui/cover.dart';
import 'koda_player.dart';
import 'play_queue.dart';

/// Connects [KodaPlayer] to everything outside the app: the lock screen, the
/// notification, media keys, headphone buttons and Control Center.
class MediaControls extends BaseAudioHandler with SeekHandler {
  MediaControls(this._player, this._artFolder) {
    _player.addListener(_update);
    _player.events.listen((_) => _update());
  }

  final KodaPlayer _player;
  final Directory _artFolder;
  String? _artFor;
  Uri? _art;

  void _update() {
    final song = _player.song;
    if (song == null) return;

    if (_artFor != song.fileName) {
      _artFor = song.fileName;
      _art = null;
      unawaited(_drawArt(song));
    }
    final item = MediaItem(
      id: song.fileName,
      title: song.title,
      artist: song.artistLine,
      duration: _player.duration,
      artUri: _art,
    );
    final shown = mediaItem.value;
    if (shown != item ||
        shown?.duration != item.duration ||
        shown?.artUri != item.artUri) {
      mediaItem.add(item);
    }

    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          _player.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        androidCompactActionIndices: const [0, 1, 2],
        systemActions: const {MediaAction.seek},
        processingState: _player.buffering
            ? AudioProcessingState.buffering
            : AudioProcessingState.ready,
        playing: _player.playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        shuffleMode: _player.shuffled
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
        repeatMode: switch (_player.repeat) {
          QueueRepeat.off => AudioServiceRepeatMode.none,
          QueueRepeat.all => AudioServiceRepeatMode.all,
          QueueRepeat.one => AudioServiceRepeatMode.one,
        },
      ),
    );
  }

  Future<void> _drawArt(Song song) async {
    final design = CoverDesign.song(song);
    final file = File(p.join(_artFolder.path, 'cover-${design.hashCode}.png'));
    try {
      await _artFolder.create(recursive: true);
      await file.writeAsBytes(await design.toPng(600));
    } on FileSystemException {
      return; // The controls work without a picture.
    }
    if (_artFor != song.fileName) return;
    _art = file.uri;
    _update();
  }

  @override
  Future<void> play() => _player.play();
  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> seek(Duration position) => _player.seek(position);
  @override
  Future<void> skipToNext() => _player.next();
  @override
  Future<void> skipToPrevious() => _player.previous();
  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async =>
      _player.setShuffled(shuffleMode != AudioServiceShuffleMode.none);
  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async =>
      _player.setRepeat(switch (repeatMode) {
        AudioServiceRepeatMode.none => QueueRepeat.off,
        AudioServiceRepeatMode.one => QueueRepeat.one,
        _ => QueueRepeat.all,
      });

  @override
  Future<void> stop() async {
    await _player.stop();
    playbackState.add(PlaybackState());
    await super.stop();
  }
}
