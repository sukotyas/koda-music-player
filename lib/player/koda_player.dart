import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../data/collection.dart';
import '../data/network.dart';
import '../data/settings.dart';
import '../downloads/downloads.dart';
import '../library/listing.dart';
import '../library/song.dart';
import 'play_queue.dart';

typedef NowPlaying = ({String? fileName, bool playing});

/// Plays the queue.
///
/// The audio engine is only ever given the current song and the one after it.
/// That keeps transitions smooth and lets playback continue in the background,
/// while [PlayQueue] stays in charge of order, shuffle and repeat.
class KodaPlayer extends ChangeNotifier {
  KodaPlayer(this._settings, this._network, this._downloads, this._collection) {
    _subscriptions = [
      _audio.currentIndexStream.listen(_onIndex),
      _audio.playerStateStream.listen(_onState),
      _audio.errorStream.listen(_onError),
      _audio.durationStream.listen((_) => notifyListeners()),
      _audio.positionStream.listen(_onPosition),
    ];
    _downloads.addListener(_prepareFollowing);
    unawaited(_audio.setVolume(_settings.volume));
  }

  static const _maxFailuresInARow = 4;

  final Settings _settings;
  final Network _network;
  final Downloads _downloads;
  final Collection _collection;
  final AudioPlayer _audio = AudioPlayer();
  final PlayQueue _queue = PlayQueue();
  final _messages = StreamController<String>.broadcast();
  late final List<StreamSubscription<void>> _subscriptions;

  /// What the audio engine holds, in its order: the current song at
  /// [_engineIndex], and usually the following one.
  List<({QueueEntry entry, Uri uri})> _engine = [];
  int _engineIndex = 0;
  int _loadToken = 0;
  bool _loading = false;

  /// True when the current song isn't in the engine and must be loaded first.
  bool _unloaded = true;
  int _failuresInARow = 0;
  bool _completed = false;
  bool _countedAsStarted = false;
  bool _countedAsListened = false;
  Future<void> _preparing = Future.value();
  Future<void> _ending = Future.value();

  /// Only the song and whether it plays, for rows that highlight it.
  final ValueNotifier<NowPlaying> now = ValueNotifier((
    fileName: null,
    playing: false,
  ));

  /// Problems worth telling the listener about.
  Stream<String> get messages => _messages.stream;

  QueueEntry? get entry => _queue.current;
  Song? get song => _queue.current?.song;
  List<QueueEntry> get upcoming => _queue.upcoming;
  bool get shuffled => _queue.shuffled;
  QueueRepeat get repeat => _queue.repeat;
  bool get hasNext => _queue.next != null;
  bool get playing => _audio.playing;

  /// Waiting for audio, either at the start or because the connection is slow.
  bool get buffering =>
      _loading ||
      _audio.playing && _audio.processingState == ProcessingState.buffering;

  Duration? get duration => _unloaded ? null : _audio.duration;
  Duration get position => _unloaded ? Duration.zero : _audio.position;
  Duration get bufferedPosition =>
      _unloaded ? Duration.zero : _audio.bufferedPosition;
  Stream<Duration> get positionStream => _audio.positionStream;

  /// Fires whenever the lock screen should be told something new.
  Stream<void> get events => _audio.playbackEventStream;

  // Starting

  /// Plays [songs], starting with the one at [start]. Leaves shuffle as it is
  /// unless [shuffle] says otherwise.
  Future<void> playSongs(List<Song> songs, {int? start, bool? shuffle}) async {
    if (songs.isEmpty) return;
    _queue.replace(songs, start: start, shuffle: shuffle);
    await _load();
  }

  Future<void> playEntry(QueueEntry entry) async {
    if (_queue.jumpTo(entry.id)) await _load();
  }

  void playNext(Song song) => _addToQueue(() => _queue.playNext(song));
  void addToQueue(Song song) => _addToQueue(() => _queue.add(song));

  void _addToQueue(VoidCallback add) {
    final wasEmpty = _queue.current == null;
    add();
    if (wasEmpty) {
      unawaited(_load());
    } else {
      _queueChanged();
    }
  }

  // Controls

  Future<void> play() async {
    if (_queue.current == null) return;
    if (_unloaded) return _load();
    // Going back to the start after the last song would undo this.
    await _ending;
    // Doesn't finish until playback stops, so it isn't awaited.
    unawaited(_audio.play());
  }

  Future<void> pause() => _audio.pause();
  Future<void> toggle() => playing ? pause() : play();

  Future<void> seek(Duration position) async {
    if (!_unloaded) await _audio.seek(position);
  }

  Future<void> next() async {
    final next = _queue.next;
    if (next == null) return;
    _queue.jumpTo(next.id);
    await _load(automatic: true);
  }

  /// Back to the start of the song, or to the previous song near its start.
  Future<void> previous() async {
    final previous = _queue.previous;
    if (previous == null || position > const Duration(seconds: 3)) {
      return seek(Duration.zero);
    }
    _queue.jumpTo(previous.id);
    await _load();
  }

  Future<void> stop() async {
    _loadToken++;
    _loading = false;
    _unloaded = true;
    await _audio.stop();
    _changed();
  }

  void setShuffled(bool on) {
    _queue.setShuffled(on);
    _queueChanged();
  }

  void setRepeat(QueueRepeat mode) {
    _queue.repeat = mode;
    unawaited(
      _audio.setLoopMode(mode == QueueRepeat.one ? LoopMode.one : LoopMode.off),
    );
    _queueChanged();
  }

  double get volume => _settings.volume;
  void setVolume(double volume) {
    _settings.volume = volume;
    unawaited(_audio.setVolume(_settings.volume));
    notifyListeners();
  }

  void removeFromQueue(QueueEntry entry) {
    _queue.remove(entry.id);
    _queueChanged();
  }

  void moveUpcoming(int from, int to) {
    _queue.moveUpcoming(from, to);
    _queueChanged();
  }

  void clearUpcoming() {
    _queue.clearUpcoming();
    _queueChanged();
  }

  void _queueChanged() {
    _changed();
    _prepareFollowing();
  }

  // Loading

  Uri _uriFor(Song song) {
    return _downloads.savedFile(song.fileName)?.uri ??
        songUri(_settings.sourceUrl ?? Uri(), song.fileName);
  }

  /// Loads and plays the current entry. [automatic] means the listener didn't
  /// pick this very song, so when it fails, trying another one is welcome.
  Future<void> _load({bool automatic = false}) async {
    final entry = _queue.current;
    if (entry == null) return;
    final token = ++_loadToken;
    _loading = true;
    _unloaded = true;
    _countedAsStarted = false;
    _countedAsListened = false;
    _changed();

    final uri = _uriFor(entry.song);
    if (!uri.isScheme('file') && _network.offline) {
      return _failed(entry, automatic: automatic);
    }
    _engine = [(entry: entry, uri: uri)];
    _engineIndex = 0;
    try {
      await _open(uri);
    } on PlayerInterruptedException {
      return;
    } on Exception {
      if (token == _loadToken) await _failed(entry, automatic: automatic);
      return;
    }
    if (token != _loadToken) return;
    _loading = false;
    _unloaded = false;
    unawaited(_audio.play());
    _changed();
    _prepareFollowing();
  }

  /// Puts only [uri] in the engine. Throws when it can't be played.
  Future<void> _open(Uri uri) async {
    final opened = _audio.setAudioSources([AudioSource.uri(uri)]);
    if (!Platform.isLinux) {
      await opened;
      return;
    }
    // On Linux, opening a broken song never finishes. It only reports an error.
    final failed = Completer<void>();
    final errors = _audio.errorStream.listen((error) {
      if (!failed.isCompleted) failed.completeError(error);
    });
    try {
      await Future.any([opened, failed.future]);
    } finally {
      await errors.cancel();
    }
  }

  /// Hands the engine the song after the current one, replacing whatever it
  /// held there, and lets go of songs that are finished.
  void _prepareFollowing() {
    _preparing = _preparing.then((_) => _prepare()).catchError((_) {
      // The song itself reports the problem once its turn comes.
    });
  }

  Future<void> _prepare() async {
    if (_unloaded || _loading) return;
    final token = _loadToken;

    if (_engineIndex > 0) {
      final finished = _engineIndex;
      // Drop the following songs too, so that a late "now at index 1" can't be
      // mistaken for having moved on.
      final total = _engine.length;
      _engine = [_engine[finished]];
      _engineIndex = 0;
      if (total > finished + 1) {
        await _audio.removeAudioSourceRange(finished + 1, total);
        if (token != _loadToken) return;
      }
      await _audio.removeAudioSourceRange(0, finished);
      await _audio.currentIndexStream
          .firstWhere((i) => i == 0)
          .timeout(const Duration(seconds: 2));
      if (token != _loadToken) return;
    }

    final following = _queue.following;
    final uri = following == null ? null : _uriFor(following.song);
    if (_engine.length > 1) {
      final held = _engine[1];
      if (held.entry.id == following?.id && held.uri == uri) return;
      final total = _engine.length;
      _engine = [_engine.first];
      await _audio.removeAudioSourceRange(1, total);
      if (token != _loadToken) return;
    }
    if (following == null || uri == null) return;
    if (!uri.isScheme('file') && _network.offline) return;
    _engine.add((entry: following, uri: uri));
    await _audio.addAudioSource(AudioSource.uri(uri));
  }

  // Engine events

  void _onIndex(int? index) {
    if (index == null || _loading || _unloaded) return;
    if (index == _engineIndex || index >= _engine.length) return;
    // The engine moved on to the following song by itself.
    _engineIndex = index;
    _countedAsStarted = false;
    _countedAsListened = false;
    _queue.jumpTo(_engine[index].entry.id);
    _changed();
    _prepareFollowing();
  }

  void _onState(PlayerState state) {
    // The engine reports the same ending again whenever play or pause is
    // pressed. Handling it twice would undo that press.
    final completed = state.processingState == ProcessingState.completed;
    if (completed && !_completed && !_loading && !_unloaded) {
      _ending = _onCompleted();
    }
    _completed = completed;
    _changed();
  }

  Future<void> _onCompleted() async {
    final following = _queue.following;
    if (following != null) {
      // The following song wasn't ready in time.
      _queue.jumpTo(following.id);
      return _load(automatic: true);
    }
    await _audio.pause();
    await _audio.seek(Duration.zero);
  }

  void _onError(PlayerException error) {
    if (_loading || _unloaded) return; // _load handles its own errors.
    final index = error.index ?? _engineIndex;
    if (index >= _engine.length) {
      // From before finished songs were let go, so it isn't clear which song
      // it means. Playback has stopped; loading the current song again shows
      // whether that is the broken one.
      unawaited(_load(automatic: true));
      return;
    }
    // The error can arrive before the news that the engine moved on.
    _engineIndex = index;
    final entry = _engine[index].entry;
    if (_queue.jumpTo(entry.id)) unawaited(_failed(entry, automatic: true));
  }

  void _onPosition(Duration position) {
    if (_loading || _unloaded || !playing) return;
    final song = this.song;
    final length = duration;
    if (song == null || length == null || position == Duration.zero) return;
    if (!_countedAsStarted) {
      // Only now is it certain that the song can be played.
      _countedAsStarted = true;
      _failuresInARow = 0;
      _collection.recordStarted(song.fileName);
    }
    if (_countedAsListened) {
      // Repeating one song: count each time around.
      if (position < const Duration(seconds: 1)) _countedAsListened = false;
      return;
    }
    const enough = Duration(seconds: 30);
    if (position >= (length < enough * 2 ? length ~/ 2 : enough)) {
      _countedAsListened = true;
      _collection.recordListened(song.fileName);
    }
  }

  Future<void> _failed(QueueEntry entry, {required bool automatic}) async {
    _loading = false;
    _unloaded = true;
    _failuresInARow++;
    final title = entry.song.title;
    _messages.add(
      _network.offline
          ? "You're offline and “$title” isn't downloaded."
          : "Couldn't play “$title”.",
    );

    if (automatic && _failuresInARow < _maxFailuresInARow) {
      final candidate = _queue.upcoming
          .where(
            (e) =>
                !_network.offline ||
                _downloads.savedFile(e.song.fileName) != null,
          )
          .firstOrNull;
      if (candidate != null) {
        _queue.jumpTo(candidate.id);
        return _load(automatic: true);
      }
    }
    _failuresInARow = 0;
    await _audio.stop();
    _changed();
  }

  void _changed() {
    now.value = (fileName: song?.fileName, playing: playing);
    notifyListeners();
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _downloads.removeListener(_prepareFollowing);
    unawaited(_messages.close());
    unawaited(_audio.dispose());
    now.dispose();
    super.dispose();
  }
}
