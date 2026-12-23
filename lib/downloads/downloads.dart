import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../data/json_file.dart';
import '../data/network.dart';
import '../data/settings.dart';
import '../library/listing.dart';

enum DownloadStatus { none, waiting, running, failed, done }

/// Songs saved on this device, and the queue that saves them.
///
/// Downloads run while Koda is open. Unfinished ones continue the next time it
/// starts.
class Downloads extends ChangeNotifier {
  Downloads(
    this._file,
    this._folder,
    this._settings,
    this._network,
    this._client,
  );

  static const _atOnce = 2;

  final JsonFile _file;
  final Directory _folder;
  final Settings _settings;
  final Network _network;
  final http.Client _client;

  /// Finished songs and their size in bytes, oldest download first.
  final Map<String, int> _done = {};

  /// Still to do, in order. Includes the running ones.
  final List<String> _pending = [];
  final Map<String, ValueNotifier<double?>> _running = {};
  final Map<String, String> _failed = {};

  /// Newest first.
  List<String> get songs => _done.keys.toList().reversed.toList();
  Set<String> get songSet => _done.keys.toSet();
  List<String> get unfinished => [..._pending, ..._failed.keys];
  int get totalBytes => _done.values.fold(0, (sum, size) => sum + size);
  bool isDone(String fileName) => _done.containsKey(fileName);

  DownloadStatus status(String fileName) {
    if (_done.containsKey(fileName)) return DownloadStatus.done;
    if (_running.containsKey(fileName)) return DownloadStatus.running;
    if (_failed.containsKey(fileName)) return DownloadStatus.failed;
    if (_pending.contains(fileName)) return DownloadStatus.waiting;
    return DownloadStatus.none;
  }

  /// From 0 to 1, or null while the size is unknown. Only while running.
  ValueListenable<double?>? progress(String fileName) => _running[fileName];
  String? failure(String fileName) => _failed[fileName];

  /// Why nothing is downloading although songs are waiting, or null.
  String? get blockedReason {
    if (_pending.isEmpty) return null;
    if (_network.offline) return 'Waiting for a connection';
    if (_settings.wifiOnly && _network.mobileData) return 'Waiting for Wi-Fi';
    return null;
  }

  /// Where a finished download is stored. Server filenames can contain
  /// characters that some disks refuse, so the stored name is a hash of it.
  File fileFor(String fileName) =>
      File(p.join(_folder.path, '${sha1.convert(utf8.encode(fileName))}.m4a'));

  /// The finished download of a song, or null when there is none. Forgets
  /// downloads whose file was deleted behind Koda's back.
  File? savedFile(String fileName) {
    if (!_done.containsKey(fileName)) return null;
    final file = fileFor(fileName);
    if (file.existsSync()) return file;
    _done.remove(fileName);
    _changed();
    return null;
  }

  Future<void> load() async {
    final json = await _file.read();
    final done = json['done'] as Map? ?? const {};
    for (final MapEntry(:key, :value) in done.entries) {
      if (await fileFor(key as String).exists()) _done[key] = value as int;
    }
    _pending.addAll((json['pending'] as List? ?? const []).cast<String>());
    _network.addListener(_resume);
    _settings.addListener(_resume);
    _resume();
  }

  void start(Iterable<String> fileNames) {
    var changed = false;
    for (final name in fileNames) {
      if (_done.containsKey(name) || _pending.contains(name)) continue;
      _failed.remove(name);
      _pending.add(name);
      changed = true;
    }
    if (!changed) return;
    _changed();
    _resume();
  }

  /// Stops waiting or running downloads, and forgets failed ones.
  void cancel(Iterable<String> fileNames) {
    for (final name in fileNames.toList()) {
      _pending.remove(name);
      _failed.remove(name);
      _running.remove(name);
    }
    _changed();
    _resume();
  }

  Future<void> remove(Iterable<String> fileNames) async {
    for (final name in fileNames.toList()) {
      if (_done.remove(name) == null) continue;
      try {
        await fileFor(name).delete();
      } on FileSystemException {
        // Already gone, which is what was asked for.
      }
    }
    _changed();
  }

  void _resume() {
    if (blockedReason != null) {
      // Let the running ones stop; they stay in the queue.
      if (_running.isNotEmpty) _running.clear();
      notifyListeners();
      return;
    }
    for (final name in _pending) {
      if (_running.length >= _atOnce) break;
      if (!_running.containsKey(name)) unawaited(_download(name));
    }
    notifyListeners();
  }

  Future<void> _download(String name) async {
    final source = _settings.sourceUrl;
    if (source == null) return;
    // This download is current for as long as it owns the entry in _running.
    final progress = _running[name] = ValueNotifier(null);
    bool cancelled() => !identical(_running[name], progress);

    final target = fileFor(name);
    final partial = File('${target.path}.${identityHashCode(progress)}.part');
    String? failure;
    var size = 0;
    try {
      await _folder.create(recursive: true);
      final response = await _client
          .send(http.Request('GET', songUri(source, name)))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw _DownloadException(
          response.statusCode == 404
              ? 'No longer on the server'
              : 'Server error ${response.statusCode}',
        );
      }
      final expected = response.contentLength;
      final out = partial.openWrite();
      final head = <int>[];
      try {
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 30),
        )) {
          if (cancelled()) return;
          if (head.length < 12) head.addAll(chunk.take(12 - head.length));
          out.add(chunk);
          size += chunk.length;
          if (expected != null && expected > 0) {
            progress.value = size / expected;
          }
        }
      } finally {
        await out.close();
      }
      if (cancelled()) return;
      if (expected != null && size != expected) {
        throw const _DownloadException('The connection was lost');
      }
      // Guards against saving a Wi-Fi sign-in page or an error page as a song.
      if (head.length < 8 ||
          ascii.decode(head.sublist(4, 8), allowInvalid: true) != 'ftyp') {
        throw const _DownloadException('Not a valid .m4a file');
      }
      await partial.rename(target.path);
    } on _DownloadException catch (e) {
      failure = e.message;
    } on FileSystemException {
      failure = 'Could not save the file. Is storage full?';
    } on Exception {
      failure = 'The connection was lost';
    } finally {
      if (await partial.exists()) await partial.delete();
    }

    if (cancelled()) {
      // Cancelled in the last moment, after the file was put in place.
      if (!_done.containsKey(name) && !_running.containsKey(name)) {
        if (await target.exists()) await target.delete();
      }
      return;
    }
    _running.remove(name);
    _pending.remove(name);
    if (failure == null) {
      _done[name] = size;
    } else {
      _failed[name] = failure;
    }
    _changed();
    _resume();
  }

  void _changed() {
    notifyListeners();
    unawaited(_file.write({'done': _done, 'pending': unfinished}));
  }

  @override
  void dispose() {
    _network.removeListener(_resume);
    _settings.removeListener(_resume);
    super.dispose();
  }
}

class _DownloadException implements Exception {
  const _DownloadException(this.message);
  final String message;
}
