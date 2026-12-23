import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'json_file.dart';

class Playlist {
  Playlist({required this.id, required this.name, List<String>? songs})
    : songs = songs ?? [];

  final String id;
  String name;

  /// Filenames, in order. A song appears at most once.
  final List<String> songs;
}

typedef ImportSummary = ({int playlists, int playlistSongs, int likes});

/// What belongs to the listener rather than the server: liked songs, playlists
/// and listening history. It lives only on this device.
class Collection extends ChangeNotifier {
  Collection(this._file, this._historyFile);

  static const _exportKind = 'koda-collection';
  static const _recentLimit = 100;

  final JsonFile _file;
  final JsonFile _historyFile;

  /// Most recently liked first.
  final List<String> _likes = [];
  Set<String> _likedSet = {};
  final List<Playlist> _playlists = [];
  final List<String> _recent = [];
  final Map<String, int> _plays = {};

  List<String> get likes => List.unmodifiable(_likes);
  List<Playlist> get playlists => List.unmodifiable(_playlists);

  /// Most recent first.
  List<String> get recent => List.unmodifiable(_recent);

  /// Most played first. Songs played only once don't count as favourites yet.
  List<String> get mostPlayed {
    final names = _plays.keys.where((name) => _plays[name]! > 1).toList();
    return names..sort((a, b) => _plays[b]!.compareTo(_plays[a]!));
  }

  Future<void> load() async {
    final json = await _file.read();
    _likes.addAll(_strings(json['likes']));
    _likedSet = _likes.toSet();
    _playlists.addAll(_readPlaylists(json['playlists']));
    final history = await _historyFile.read();
    _recent.addAll(_strings(history['recent']));
    _plays.addAll((history['plays'] as Map? ?? const {}).cast<String, int>());
  }

  // Likes

  bool isLiked(String fileName) => _likedSet.contains(fileName);

  void toggleLike(String fileName) {
    if (_likedSet.remove(fileName)) {
      _likes.remove(fileName);
    } else {
      _likedSet.add(fileName);
      _likes.insert(0, fileName);
    }
    _changed();
  }

  // Playlists

  Playlist? playlist(String id) =>
      _playlists.where((p) => p.id == id).firstOrNull;

  Playlist createPlaylist(String name, [Iterable<String> songs = const []]) {
    final playlist = Playlist(
      id: DateTime.now().microsecondsSinceEpoch.toRadixString(36),
      name: _uniqueName(name.trim().isEmpty ? 'New playlist' : name.trim()),
      songs: songs.toSet().toList(),
    );
    _playlists.add(playlist);
    _changed();
    return playlist;
  }

  void renamePlaylist(Playlist playlist, String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed == playlist.name) return;
    playlist.name = _uniqueName(trimmed);
    _changed();
  }

  void deletePlaylist(Playlist playlist) {
    _playlists.remove(playlist);
    _changed();
  }

  /// Puts a deleted playlist back where it was.
  void restorePlaylist(Playlist playlist, int index) {
    _playlists.insert(index.clamp(0, _playlists.length), playlist);
    _changed();
  }

  /// Returns how many songs were new to the playlist.
  int addToPlaylist(Playlist playlist, Iterable<String> songs) {
    final existing = playlist.songs.toSet();
    final added = songs.where(existing.add).toList();
    if (added.isEmpty) return 0;
    playlist.songs.addAll(added);
    _changed();
    return added.length;
  }

  void removeFromPlaylist(Playlist playlist, String song) {
    if (playlist.songs.remove(song)) _changed();
  }

  void insertIntoPlaylist(Playlist playlist, int index, String song) {
    if (playlist.songs.contains(song)) return;
    playlist.songs.insert(index.clamp(0, playlist.songs.length), song);
    _changed();
  }

  /// Moves a song. [to] is its position after the move.
  void moveInPlaylist(Playlist playlist, int from, int to) {
    playlist.songs.insert(to, playlist.songs.removeAt(from));
    _changed();
  }

  // History

  void recordStarted(String fileName) {
    _recent
      ..remove(fileName)
      ..insert(0, fileName);
    if (_recent.length > _recentLimit) {
      _recent.removeRange(_recentLimit, _recent.length);
    }
    _historyChanged();
  }

  void recordListened(String fileName) {
    _plays[fileName] = (_plays[fileName] ?? 0) + 1;
    _historyChanged();
  }

  // Export and import

  String export() => const JsonEncoder.withIndent('  ').convert({
    'kind': _exportKind,
    'version': 1,
    'exportedAt': DateTime.now().toUtc().toIso8601String(),
    ..._toJson(),
  });

  /// Merges an exported file into this device. Nothing already here is removed:
  /// likes are combined, and a playlist with a name that already exists gains
  /// the songs it was missing.
  ///
  /// Throws a [FormatException] when [text] isn't a Koda export.
  ImportSummary import(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const FormatException("This isn't a Koda export file.");
    }
    if (json is! Map || json['kind'] != _exportKind) {
      throw const FormatException("This isn't a Koda export file.");
    }
    if (json['version'] != 1) {
      throw const FormatException(
        'This file comes from a newer version of Koda. Update Koda first.',
      );
    }

    final newLikes = _strings(json['likes']).where(_likedSet.add).toList();
    _likes.addAll(newLikes);

    var changedPlaylists = 0;
    var addedSongs = 0;
    for (final incoming in _readPlaylists(json['playlists'])) {
      final match = _playlists
          .where((p) => p.name.toLowerCase() == incoming.name.toLowerCase())
          .firstOrNull;
      if (match == null) {
        final taken = playlist(incoming.id) != null;
        _playlists.add(
          taken
              ? Playlist(
                  id: '${incoming.id}-${_playlists.length}',
                  name: incoming.name,
                  songs: incoming.songs,
                )
              : incoming,
        );
        changedPlaylists++;
        addedSongs += incoming.songs.length;
      } else {
        final existing = match.songs.toSet();
        final missing = incoming.songs.where(existing.add).toList();
        if (missing.isEmpty) continue;
        match.songs.addAll(missing);
        changedPlaylists++;
        addedSongs += missing.length;
      }
    }
    _changed();
    return (
      playlists: changedPlaylists,
      playlistSongs: addedSongs,
      likes: newLikes.length,
    );
  }

  String _uniqueName(String name) {
    final taken = _playlists.map((p) => p.name).toSet();
    if (!taken.contains(name)) return name;
    var number = 2;
    while (taken.contains('$name $number')) {
      number++;
    }
    return '$name $number';
  }

  Map<String, dynamic> _toJson() => {
    'likes': _likes,
    'playlists': [
      for (final p in _playlists)
        {'id': p.id, 'name': p.name, 'songs': p.songs},
    ],
  };

  static List<Playlist> _readPlaylists(Object? json) => [
    if (json is List)
      for (final item in json)
        if (item is Map && item['id'] is String && item['name'] is String)
          Playlist(
            id: item['id'] as String,
            name: item['name'] as String,
            songs: _strings(item['songs']).toSet().toList(),
          ),
  ];

  static List<String> _strings(Object? json) =>
      json is List ? json.whereType<String>().toList() : [];

  void _changed() {
    notifyListeners();
    unawaited(_file.write(_toJson()));
  }

  void _historyChanged() {
    notifyListeners();
    unawaited(_historyFile.write({'recent': _recent, 'plays': _plays}));
  }
}
