import 'dart:io';
import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:koda/data/json_file.dart';
import 'package:koda/data/network.dart';
import 'package:koda/data/settings.dart';
import 'package:koda/downloads/downloads.dart';

import '../tool/fake_server.dart';

Uint8List m4a(int size) =>
    Uint8List(size)..setAll(0, [0, 0, 0, 24, ...'ftypM4A '.codeUnits]);

void main() {
  late Directory dir;
  late FakeServer server;
  late http.Client client;
  late Settings settings;
  late Network network;
  final files = <JsonFile>[];
  JsonFile file(String name) {
    files.add(JsonFile(File('${dir.path}/$name.json')));
    return files.last;
  }

  Future<void> saved() => Future.wait([for (final f in files) f.saved]);

  Future<Downloads> open() async {
    final downloads = Downloads(
      file('downloads'),
      Directory('${dir.path}/songs'),
      settings,
      network,
      client,
    );
    await downloads.load();
    return downloads;
  }

  Future<void> until(Downloads downloads, bool Function() ready) async {
    final limit = DateTime.now().add(const Duration(seconds: 5));
    while (!ready()) {
      if (DateTime.now().isAfter(limit)) fail('Timed out');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  List<String> filesOnDisk() {
    final folder = Directory('${dir.path}/songs');
    return folder.existsSync()
        ? [for (final f in folder.listSync()) f.path]
        : [];
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('koda_downloads');
    server = await FakeServer.start({
      for (final n in 'abcde'.split('')) 'X_$n.m4a': m4a(100000),
      'X_What? #1; 100%.m4a': m4a(500),
      'X_page.m4a': Uint8List.fromList(
        '<html>Sign in to Wi-Fi</html>'.codeUnits,
      ),
    });
    client = http.Client();
    network = Network.fixed([ConnectivityResult.wifi]);
    settings = Settings(file('settings'));
    settings.sourceUrl = server.nginx;
  });
  tearDown(() async {
    client.close();
    await server.stop();
    await saved();
    files.clear();
    await dir.delete(recursive: true);
  });

  test('saves songs and remembers them after a restart', () async {
    final names = ['X_a.m4a', 'X_b.m4a', 'X_c.m4a', 'X_What? #1; 100%.m4a'];
    final downloads = await open();
    downloads.start(names);
    expect(downloads.status('X_a.m4a'), DownloadStatus.running);
    expect(downloads.status('X_c.m4a'), DownloadStatus.waiting);
    await until(downloads, () => names.every(downloads.isDone));
    expect(downloads.totalBytes, 300500);
    expect(await downloads.fileFor('X_a.m4a').length(), 100000);

    await saved();
    final reopened = await open();
    expect(reopened.songSet, names.toSet());
    await reopened.remove(['X_a.m4a']);
    expect(reopened.status('X_a.m4a'), DownloadStatus.none);
    expect(filesOnDisk(), hasLength(3));
  });

  test('forgets a song whose file was deleted from outside', () async {
    final downloads = await open();
    downloads.start(['X_a.m4a', 'X_b.m4a']);
    await until(downloads, () => downloads.songs.length == 2);
    await Directory('${dir.path}/songs').delete(recursive: true);

    expect(downloads.savedFile('X_a.m4a'), isNull);
    expect(downloads.status('X_a.m4a'), DownloadStatus.none);
    downloads.start(['X_a.m4a']);
    await until(downloads, () => downloads.isDone('X_a.m4a'));
    expect(downloads.savedFile('X_a.m4a')?.lengthSync(), 100000);
  });

  test('refuses files that are not songs', () async {
    final downloads = await open();
    downloads.start(['X_page.m4a', 'X_missing.m4a']);
    await until(
      downloads,
      () =>
          downloads.failure('X_missing.m4a') != null &&
          downloads.failure('X_page.m4a') != null,
    );
    expect(downloads.failure('X_page.m4a'), 'Not a valid .m4a file');
    expect(downloads.failure('X_missing.m4a'), 'No longer on the server');
    expect(filesOnDisk(), isEmpty);
  });

  test('a failed download can be tried again', () async {
    server.failWith = 500;
    final downloads = await open();
    downloads.start(['X_a.m4a']);
    await until(
      downloads,
      () => downloads.status('X_a.m4a') == DownloadStatus.failed,
    );
    server.failWith = null;
    downloads.start(['X_a.m4a']);
    await until(downloads, () => downloads.isDone('X_a.m4a'));
  });

  test('waits for Wi-Fi on mobile data, unless allowed', () async {
    network.update([ConnectivityResult.mobile]);
    final downloads = await open();
    downloads.start(['X_a.m4a']);
    expect(downloads.status('X_a.m4a'), DownloadStatus.waiting);
    expect(downloads.blockedReason, 'Waiting for Wi-Fi');
    expect(server.requests, isEmpty);
    settings.wifiOnly = false;
    await until(downloads, () => downloads.isDone('X_a.m4a'));
    expect(downloads.blockedReason, isNull);
  });

  test('losing Wi-Fi halfway pauses, and continues when it is back', () async {
    server.chunkDelay = const Duration(milliseconds: 40);
    final downloads = await open();
    downloads.start(['X_a.m4a']);
    await until(
      downloads,
      () => (downloads.progress('X_a.m4a')?.value ?? 0) > 0,
    );
    network.update([ConnectivityResult.mobile]);
    expect(downloads.status('X_a.m4a'), DownloadStatus.waiting);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(downloads.isDone('X_a.m4a'), isFalse);
    expect(filesOnDisk(), isEmpty);
    network.update([ConnectivityResult.wifi]);
    await until(downloads, () => downloads.isDone('X_a.m4a'));
    expect(await downloads.fileFor('X_a.m4a').length(), 100000);
  });

  test(
    'cancelling, and starting again at once, leaves one good file',
    () async {
      server.chunkDelay = const Duration(milliseconds: 20);
      final downloads = await open();
      downloads.start(['X_a.m4a', 'X_b.m4a']);
      await until(
        downloads,
        () => (downloads.progress('X_a.m4a')?.value ?? 0) > 0,
      );
      downloads.cancel(['X_a.m4a', 'X_b.m4a']);
      expect(downloads.status('X_a.m4a'), DownloadStatus.none);
      downloads.start(['X_a.m4a']);
      await until(downloads, () => downloads.isDone('X_a.m4a'));
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(filesOnDisk(), hasLength(1));
      expect(downloads.isDone('X_b.m4a'), isFalse);
    },
  );

  test('unfinished downloads continue after a restart', () async {
    network.update([ConnectivityResult.none]);
    final first = await open();
    first.start(['X_a.m4a', 'X_b.m4a']);
    expect(first.blockedReason, 'Waiting for a connection');
    await saved();
    first.dispose();
    network.update([ConnectivityResult.wifi]);
    final second = await open();
    await until(
      second,
      () => second.isDone('X_a.m4a') && second.isDone('X_b.m4a'),
    );
  });
}
