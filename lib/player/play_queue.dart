import 'dart:math';

import '../library/song.dart';

enum QueueRepeat { off, all, one }

/// One place in the queue. The same song can be queued more than once, so
/// entries are told apart by [id].
class QueueEntry {
  QueueEntry._(this.id, this.song, {required this.added});

  final int id;
  final Song song;

  /// True when the listener added it by hand ("Play next", "Add to queue")
  /// rather than it coming from the list that was started.
  final bool added;
}

/// What plays, and in which order. Plain logic with no audio in it.
class PlayQueue {
  PlayQueue([Random? random]) : _random = random ?? Random();

  final Random _random;
  int _nextId = 0;

  /// In playing order.
  List<QueueEntry> _entries = [];

  /// The unshuffled order, kept only while shuffle is on.
  List<QueueEntry>? _unshuffled;
  int _index = -1;

  QueueRepeat repeat = QueueRepeat.off;

  List<QueueEntry> get entries => List.unmodifiable(_entries);
  int get index => _index;
  bool get shuffled => _unshuffled != null;
  QueueEntry? get current => _index < 0 ? null : _entries[_index];
  List<QueueEntry> get upcoming =>
      _index < 0 ? const [] : _entries.sublist(_index + 1);

  /// Replaces the queue with [songs] and points at the one at [start]. Without
  /// [start], playback begins at the top, or anywhere when shuffling.
  void replace(List<Song> songs, {int? start, bool? shuffle}) {
    final shuffling = shuffle ?? shuffled;
    _entries = [for (final song in songs) _entry(song, added: false)];
    _unshuffled = null;
    if (_entries.isEmpty) {
      _index = -1;
      return;
    }
    _index = start ?? (shuffling ? _random.nextInt(_entries.length) : 0);
    if (shuffling) setShuffled(true);
  }

  void setShuffled(bool on) {
    if (on == shuffled) return;
    if (on) {
      _unshuffled = _entries.where((e) => !e.added).toList();
      if (_index < 0) return;
      final now = _entries[_index];
      final next = _entries.skip(_index + 1).where((e) => e.added).toList();
      final rest = _unshuffled!.where((e) => e != now).toList()
        ..shuffle(_random);
      _entries = [now, ...next, ...rest];
      _index = 0;
    } else {
      final order = _unshuffled!;
      _unshuffled = null;
      if (_index < 0) return;
      final now = _entries[_index];
      final next = _entries.skip(_index + 1).where((e) => e.added).toList();
      // Continue from the current song's place in the original order. If it was
      // added by hand, continue after the last original song that played.
      final anchor = now.added
          ? _entries.take(_index).where((e) => !e.added).lastOrNull
          : now;
      final at = anchor == null ? 0 : order.indexOf(anchor) + 1;
      _entries = [
        ...order.take(at),
        if (now.added) now,
        ...next,
        ...order.skip(at),
      ];
      _index = _entries.indexOf(now);
    }
  }

  /// Queues [song] right after the current one.
  void playNext(Song song) => _insert(_index + 1, song);

  /// Queues [song] after everything else added by hand, but before the rest of
  /// the list that is playing.
  void add(Song song) {
    var at = _index + 1;
    while (at < _entries.length && _entries[at].added) {
      at++;
    }
    _insert(at, song);
  }

  void _insert(int at, Song song) {
    _entries.insert(at, _entry(song, added: true));
    if (_index < 0) _index = 0;
  }

  /// Removes an upcoming or past entry. The current one stays.
  void remove(int id) {
    final at = _entries.indexWhere((e) => e.id == id);
    if (at < 0 || at == _index) return;
    final entry = _entries.removeAt(at);
    _unshuffled?.remove(entry);
    if (at < _index) _index--;
  }

  /// Moves an entry within [upcoming]. [to] is its position after the move.
  void moveUpcoming(int from, int to) {
    final base = _index + 1;
    _entries.insert(base + to, _entries.removeAt(base + from));
  }

  void clearUpcoming() {
    final removed = upcoming.toSet();
    _entries.removeRange(_index + 1, _entries.length);
    _unshuffled?.removeWhere(removed.contains);
  }

  /// What follows when the current song ends by itself. Null at the end of the
  /// queue, and while one song repeats.
  QueueEntry? get following => repeat == QueueRepeat.one ? null : _neighbour(1);

  /// What the "next" button leads to. Unlike [following], it leaves a song that
  /// is on repeat.
  QueueEntry? get next => _neighbour(1);
  QueueEntry? get previous => _neighbour(-1);

  QueueEntry? _neighbour(int step) {
    if (_index < 0) return null;
    final at = _index + step;
    if (at >= 0 && at < _entries.length) return _entries[at];
    if (repeat != QueueRepeat.all) return null;
    return step > 0 ? _entries.first : _entries.last;
  }

  /// Makes the entry with [id] current. Returns false when it is gone.
  bool jumpTo(int id) {
    final at = _entries.indexWhere((e) => e.id == id);
    if (at < 0) return false;
    _index = at;
    return true;
  }

  QueueEntry _entry(Song song, {required bool added}) =>
      QueueEntry._(_nextId++, song, added: added);
}
