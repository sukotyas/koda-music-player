import 'dart:convert';
import 'dart:io';

/// A small JSON document on disk.
///
/// Writes go to a temporary file first and are then renamed into place, so a
/// crash halfway never leaves a damaged file behind.
class JsonFile {
  JsonFile(this.file);

  final File file;
  Future<void> _lastWrite = Future.value();

  /// Completes when everything handed to [write] so far is on disk.
  Future<void> get saved => _lastWrite;

  Future<Map<String, dynamic>> read() async {
    if (!await file.exists()) return {};
    try {
      return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } on Object {
      // Keep the unreadable file for recovery rather than overwriting it.
      await file.rename('${file.path}.damaged');
      return {};
    }
  }

  /// Saves [data]. It is encoded immediately, and saves happen in order.
  Future<void> write(Map<String, dynamic> data) {
    final text = jsonEncode(data);
    return _lastWrite = _lastWrite.catchError((_) {}).then((_) async {
      await file.parent.create(recursive: true);
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(text, flush: true);
      await temporary.rename(file.path);
    });
  }
}
