import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/json_file.dart';
import '../data/settings.dart';
import 'listing.dart';
import 'song.dart';
import 'text.dart';

class Artist {
  Artist(this.key, this.name);

  final String key;
  final String name;

  /// Songs this artist leads, then songs they are featured on.
  final List<Song> songs = [];
  final List<Song> featuredOn = [];

  List<Song> get allSongs => [...songs, ...featuredOn];
}

typedef SearchResults = ({List<Song> songs, List<Artist> artists});

/// Every song Koda knows about: what the server lists, plus downloaded songs
/// that have since been removed from the server.
class Library extends ChangeNotifier {
  Library(this._file, this._settings, this._client);

  final JsonFile _file;
  final Settings _settings;
  final http.Client _client;

  Map<String, Song> _listed = {};
  Set<String> _kept = {};
  Map<String, DateTime> _firstSeen = {};

  Map<String, Song> _byName = {};
  List<Song> _songs = [];
  Map<String, Artist> _artists = {};
  List<Artist> _sortedArtists = [];

  bool _refreshing = false;
  String? _error;
  int _refreshToken = 0;

  /// All songs, by title.
  List<Song> get songs => _songs;

  /// All artists, by name.
  List<Artist> get artists => _sortedArtists;
  bool get refreshing => _refreshing;

  /// Why the last refresh failed, in words for the user.
  String? get error => _error;

  Song? song(String fileName) => _byName[fileName];
  Artist? artist(String name) => _artists[fold(name)];

  /// The songs for [fileNames]. Names no longer in the library still give a
  /// song (everything about it is in the name), so playlists can show them.
  List<Song> resolve(Iterable<String> fileNames) => [
    for (final name in fileNames) _byName[name] ?? Song.fromFileName(name),
  ];

  /// Newest first. Empty when there is nothing to tell songs apart by.
  List<Song> get newlyAdded {
    final dated = _songs.where((s) => s.addedAt != null).toList();
    if (dated.map((s) => s.addedAt).toSet().length < 2) return const [];
    return dated..sort((a, b) => b.addedAt!.compareTo(a.addedAt!));
  }

  Future<void> load() async {
    final json = await _file.read();
    _firstSeen = {
      for (final MapEntry(:key, :value)
          in (json['firstSeen'] as Map? ?? const {}).entries)
        key as String: DateTime.parse(value as String),
    };
    _listed = {
      for (final MapEntry(:key, :value)
          in (json['songs'] as Map? ?? const {}).entries)
        key as String: Song.fromFileName(
          key,
          addedAt: value == null
              ? _firstSeen[key]
              : DateTime.parse(value as String),
        ),
    };
    _rebuild();
  }

  /// Keeps downloaded songs in the library even when the server drops them.
  void keep(Set<String> fileNames) {
    if (setEquals(_kept, fileNames)) return;
    final changesLibrary = _kept
        .union(fileNames)
        .difference(_kept.intersection(fileNames))
        .any((name) => !_listed.containsKey(name));
    _kept = {...fileNames};
    if (changesLibrary) _rebuild();
  }

  /// Forgets the listing. Used when the folder address changes.
  void clear() {
    _refreshToken++;
    _refreshing = false;
    _error = null;
    _listed = {};
    _firstSeen = {};
    _rebuild();
    unawaited(_save(const []));
  }

  /// Fetches the folder listing. On failure the current songs stay as they are
  /// and [error] says what went wrong.
  Future<void> refresh() async {
    final source = _settings.sourceUrl;
    if (source == null) return;
    final token = ++_refreshToken;
    _refreshing = true;
    _error = null;
    notifyListeners();

    try {
      final files = await fetchListing(_client, source);
      if (token != _refreshToken) return;
      final now = DateTime.now().toUtc();
      for (final file in files) {
        _firstSeen.putIfAbsent(file.name, () => now);
      }
      _listed = {
        for (final file in files)
          file.name: Song.fromFileName(
            file.name,
            addedAt: file.modified ?? _firstSeen[file.name],
          ),
      };
      _refreshing = false;
      _rebuild();
      unawaited(_save(files));
    } on LibraryException catch (e) {
      if (token != _refreshToken) return;
      _refreshing = false;
      _error = e.message;
      notifyListeners();
    }
  }

  /// Downloads and reads the listing at [source].
  /// Throws a [LibraryException] when it can't be used.
  static Future<List<ListedFile>> fetchListing(
    http.Client client,
    Uri source,
  ) async {
    final http.Response response;
    try {
      response = await client.get(source).timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw LibraryException('${source.host} took too long to answer.');
    } on Exception catch (e) {
      if (e is HandshakeException) {
        throw LibraryException(
          "${source.host} doesn't have a valid security certificate.",
        );
      }
      throw LibraryException(
        "Can't reach ${source.host}. Check your connection and the address.",
      );
    }

    switch (response.statusCode) {
      case 200:
        break;
      case 401 || 403:
        throw LibraryException(
          "The server won't show this folder (error ${response.statusCode}). "
          'Folder listing may be turned off.',
        );
      case 404:
        throw const LibraryException(
          "This folder doesn't exist on the server (error 404).",
        );
      default:
        throw LibraryException(
          'The server answered with error ${response.statusCode}.',
        );
    }

    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    final files = parseListing(body, source);
    if (files.isEmpty) {
      throw const LibraryException('No .m4a songs are listed at this address.');
    }
    return files;
  }

  /// Every word of [query] must match the title or an artist. Matches at the
  /// start of a title or name come first.
  SearchResults search(String query) {
    final words = fold(query).split(' ').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return (songs: const [], artists: const []);
    final phrase = words.join(' ');

    int? score(String text) {
      if (!words.every(text.contains)) return null;
      if (text.startsWith(phrase)) return 0;
      if (' $text'.contains(' $phrase')) return 1;
      if (words.every((w) => ' $text'.contains(' $w'))) return 2;
      return 3;
    }

    final songs = <(int, Song)>[];
    for (final song in _songs) {
      final byTitle = score(song.foldedTitle);
      final byAll =
          byTitle ?? score('${song.foldedArtists} ${song.foldedTitle}');
      if (byAll == null) continue;
      songs.add((byTitle ?? byAll + 4, song));
    }
    final artists = <(int, Artist)>[
      for (final artist in _sortedArtists)
        if (score(artist.key) case final s?) (s, artist),
    ];
    return (songs: _ranked(songs), artists: _ranked(artists));
  }

  /// Stable sort: equal scores keep their alphabetical order.
  static List<T> _ranked<T>(List<(int, T)> scored) {
    final buckets = <int, List<T>>{};
    for (final (score, item) in scored) {
      (buckets[score] ??= []).add(item);
    }
    return [for (final s in buckets.keys.toList()..sort()) ...buckets[s]!];
  }

  void _rebuild() {
    _byName = {
      for (final name in _kept) name: Song.fromFileName(name),
      ..._listed,
    };
    _songs = _byName.values.toList()
      ..sort((a, b) {
        final byTitle = a.foldedTitle.compareTo(b.foldedTitle);
        return byTitle != 0 ? byTitle : a.fileName.compareTo(b.fileName);
      });

    // The same artist can be spelled "JAY Z" and "Jay-Z". Show the most common.
    final spellings = <String, Map<String, int>>{};
    for (final song in _songs) {
      for (final name in song.allArtists) {
        final counts = spellings[fold(name)] ??= {};
        counts[name] = (counts[name] ?? 0) + 1;
      }
    }
    _artists = {
      for (final MapEntry(:key, :value) in spellings.entries)
        key: Artist(
          key,
          value.entries.reduce((a, b) => b.value > a.value ? b : a).key,
        ),
    };
    for (final song in _songs) {
      for (final name in song.artists) {
        _artists[fold(name)]!.songs.add(song);
      }
      for (final name in song.featured) {
        _artists[fold(name)]!.featuredOn.add(song);
      }
    }
    _sortedArtists = _artists.values.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    notifyListeners();
  }

  Future<void> _save(List<ListedFile> files) => _file.write({
    'songs': {
      for (final file in files) file.name: file.modified?.toIso8601String(),
    },
    'firstSeen': {
      for (final file in files)
        file.name: ?_firstSeen[file.name]?.toIso8601String(),
    },
  });
}

class LibraryException implements Exception {
  const LibraryException(this.message);
  final String message;

  @override
  String toString() => message;
}
