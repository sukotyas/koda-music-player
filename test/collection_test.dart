import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:koda/data/collection.dart';
import 'package:koda/data/json_file.dart';
import 'package:koda/data/settings.dart';
import 'package:koda/library/library.dart';

void main() {
  late Directory dir;
  final files = <JsonFile>[];
  Future<void> settle() => Future.wait([for (final f in files) f.saved]);
  setUp(() async => dir = await Directory.systemTemp.createTemp('koda_data'));
  tearDown(() async {
    await settle();
    files.clear();
    await dir.delete(recursive: true);
  });
  JsonFile file(String name) {
    files.add(JsonFile(File('${dir.path}/$name.json')));
    return files.last;
  }

  Future<Collection> open([String device = 'a']) async {
    final c = Collection(file('$device-user'), file('$device-history'));
    await c.load();
    return c;
  }

  test('likes, playlists and history survive a restart', () async {
    final c = await open();
    c
      ..toggleLike('1')
      ..toggleLike('2')
      ..toggleLike('3')
      ..toggleLike('1');
    final list = c.createPlaylist(' Road trip ', ['1', '2', '1']);
    c
      ..addToPlaylist(list, ['2', '3'])
      ..moveInPlaylist(list, 2, 0)
      ..recordStarted('1')
      ..recordStarted('2')
      ..recordStarted('1')
      ..recordListened('1')
      ..recordListened('2')
      ..recordListened('2');
    await settle();

    final again = await open();
    expect(again.likes, ['3', '2']);
    expect(again.playlists.single.name, 'Road trip');
    expect(again.playlists.single.songs, ['3', '1', '2']);
    expect(again.recent, ['1', '2']);
    expect(again.mostPlayed, ['2']);
  });

  test('playlist names stay unique', () async {
    final c = await open();
    c
      ..createPlaylist('Mix')
      ..createPlaylist('Mix');
    expect(c.playlists.map((p) => p.name), ['Mix', 'Mix 2']);
  });

  test('export and import merge without losing anything', () async {
    final phone = await open('phone');
    phone
      ..toggleLike('1')
      ..createPlaylist('Shared', ['1', '2'])
      ..createPlaylist('Phone only', ['5']);
    final mac = await open('mac');
    mac
      ..toggleLike('9')
      ..createPlaylist('shared', ['2', '3']);

    final summary = mac.import(phone.export());
    expect(summary, (playlists: 2, playlistSongs: 2, likes: 1));
    expect(mac.likes, ['9', '1']);
    expect(mac.playlists.map((p) => p.name), ['shared', 'Phone only']);
    expect(mac.playlists.first.songs, ['2', '3', '1']);

    expect(mac.import(phone.export()), (
      playlists: 0,
      playlistSongs: 0,
      likes: 0,
    ));
    expect(mac.playlists, hasLength(2));
  });

  test('import rejects other files and leaves the collection alone', () async {
    final c = await open();
    c.toggleLike('1');
    for (final bad in [
      '',
      'hello',
      '[]',
      '{"kind":"other"}',
      '{"kind":"koda-collection","version":2}',
    ]) {
      expect(() => c.import(bad), throwsFormatException, reason: bad);
    }
    expect(c.likes, ['1']);
  });

  test('a damaged file is set aside, not overwritten', () async {
    await File('${dir.path}/a-user.json').writeAsString('{"likes": ["1"');
    final c = await open();
    expect(c.likes, isEmpty);
    expect(
      await File('${dir.path}/a-user.json.damaged').readAsString(),
      '{"likes": ["1"',
    );
  });

  test('comes without a folder address', () async {
    final settings = Settings(file('settings'));
    await settings.load();
    expect(settings.sourceUrl, isNull);
  });

  group('library', () {
    late Settings settings;
    var page = '';
    var status = 200;
    late Library library;
    String link(String name, [String date = '']) =>
        '<a href="${Uri.encodeComponent(name)}">x</a> $date\n';
    setUp(() {
      status = 200;
      settings = Settings(file('settings'))
        ..sourceUrl = Uri.parse('https://e.com/m/');
      library = Library(
        file('library'),
        settings,
        MockClient((_) async => http.Response.bytes(page.codeUnits, status)),
      );
    });

    test('groups spellings of one artist, and featured songs', () async {
      page =
          link('Jay-Z_A.m4a') +
          link('Jay-Z_B.m4a') +
          link('JAY Z_C.m4a') +
          link('Q_D_feat jay-z.m4a');
      await library.refresh();
      final artist = library.artist('jay z')!;
      expect(artist.name, 'Jay-Z');
      expect(artist.songs.map((s) => s.title), ['A', 'B', 'C']);
      expect(artist.featuredOn.map((s) => s.title), ['D']);
      expect(library.artists.map((a) => a.name), ['Jay-Z', 'Q']);
    });

    test('search ranks titles that start with the words first', () async {
      page =
          link('Moon_Zebra.m4a') +
          link('A_Half Moon.m4a') +
          link('B_Moonlight.m4a') +
          link('C_Other.m4a');
      await library.refresh();
      final found = library.search('MOON');
      expect(found.songs.map((s) => s.title), [
        'Moonlight',
        'Half Moon',
        'Zebra',
      ]);
      expect(found.artists.map((a) => a.name), ['Moon']);
      expect(library.search('zebra moon').songs, hasLength(1));
      expect(library.search('  ').songs, isEmpty);
    });

    test('a failed refresh keeps the songs and says why', () async {
      page =
          link('A_B.m4a', '01-Feb-2026 10:00') +
          link('A_C.m4a', '01-Mar-2026 10:00');
      await library.refresh();
      expect(library.newlyAdded.map((s) => s.title), ['C', 'B']);
      status = 403;
      await library.refresh();
      expect(library.songs, hasLength(2));
      expect(library.error, contains('403'));
      expect(library.refreshing, isFalse);

      await settle();
      final reopened = Library(
        file('library'),
        settings,
        MockClient((_) async => http.Response('', 500)),
      );
      await reopened.load();
      expect(reopened.songs, hasLength(2));
      expect(reopened.newlyAdded.first.title, 'C');
    });

    test('without dates, songs that show up later count as new', () async {
      page = link('A_B.m4a');
      await library.refresh();
      expect(library.newlyAdded, isEmpty);
      page += link('A_New.m4a');
      await library.refresh();
      expect(library.newlyAdded.first.title, 'New');
    });

    test('downloaded songs stay after the server drops them', () async {
      page = link('A_B.m4a') + link('A_C.m4a');
      await library.refresh();
      library.keep({'A_B.m4a'});
      page = link('A_C.m4a');
      await library.refresh();
      expect(library.songs.map((s) => s.title), ['B', 'C']);
      library.keep({});
      expect(library.songs.map((s) => s.title), ['C']);
    });
  });
}
