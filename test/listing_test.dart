import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:koda/library/library.dart';
import 'package:koda/library/listing.dart';

import '../tool/fake_server.dart';

void main() {
  final base = Uri.parse('https://example.com/my%20music/');
  List<String> names(String body) => [
    for (final f in parseListing(body, base)) f.name,
  ];

  group('real listings', () {
    late FakeServer server;
    late http.Client client;
    setUp(() async {
      client = http.Client();
      server = await FakeServer.start({
        for (final name in fakeSongs) name: Uint8List(10),
      });
    });
    tearDown(() async {
      client.close();
      await server.stop();
    });

    for (final style in ['nginx', 'apache']) {
      test('$style: every name survives, and leads back to its file', () async {
        final source = style == 'nginx' ? server.nginx : server.apache;
        final files = await Library.fetchListing(client, source);
        expect(files.map((f) => f.name), fakeSongs);
        expect(files.first.modified, DateTime.utc(2026, 1, 1, 9, 30));
        expect(files[11].modified, DateTime.utc(2026, 12, 12, 9, 30));
        for (final file in files) {
          final response = await client.get(songUri(source, file.name));
          expect(response.statusCode, 200, reason: file.name);
        }
      });
    }

    test('explains failures', () async {
      Future<void> expectMessage(Uri url, String part) => expectLater(
        Library.fetchListing(client, url),
        throwsA(
          isA<LibraryException>().having(
            (e) => e.message,
            'message',
            contains(part),
          ),
        ),
      );
      await expectMessage(server.nginx.resolve('/nowhere/'), '404');
      server.failWith = 403;
      await expectMessage(server.nginx, 'listing may be turned off');
      server.failWith = 500;
      await expectMessage(server.nginx, '500');
      await expectMessage(Uri.parse('http://localhost:1/'), "Can't reach");
    });
  });

  test('Caddy: reads ./ links and <time> dates', () {
    final files = parseListing(
      '''
      <table><tr class="file"><td><a href="./A_B.m4a"><svg></svg><span>A_B.m4a</span></a></td>
      <td><time datetime="2026-03-04T05:06:07Z">03/04/2026</time></td></tr></table>''',
      base,
    );
    expect(files, [
      (name: 'A_B.m4a', modified: DateTime.utc(2026, 3, 4, 5, 6, 7)),
    ]);
  });

  test('reads a plain list of links without dates', () {
    final files = parseListing(
      '''
      <h1>Audio files</h1><ul>
      <li><a href="/files/Paper%20Boats%20-%20The%20Long%20Way.m4a">x</a></li><li><a href="/files/A%20-%20B.m4a">x</a></li>
      </ul><p><a href="/">Back</a></p>''',
      Uri.parse('https://example.com/files/'),
    );
    expect(files, [
      (name: 'Paper Boats - The Long Way.m4a', modified: null),
      (name: 'A - B.m4a', modified: null),
    ]);
  });

  test('accepts absolute paths and full addresses in the same folder', () {
    expect(names('<a href="/my%20music/A_B.m4a">x</a>'), ['A_B.m4a']);
    expect(names('<a href="https://example.com/my%20music/A_B.m4a">x</a>'), [
      'A_B.m4a',
    ]);
  });

  test('ignores everything that is not a song in this folder', () {
    expect(
      names('''
        <a href="../">../</a> <a href="?C=N;O=D">Name</a> <a>none</a>
        <a href="sub/A_B.m4a">x</a> <a href="/other/A_B.m4a">x</a>
        <a href="cover.jpg">x</a> <a href="A_B.mp3">x</a>
        <a href="._A_B.m4a">x</a>
        <a href="latin%E9.m4a">x</a>'''),
      isEmpty,
    );
  });

  test('reads a % that the server forgot to escape', () {
    expect(names('<a href="A_100% Sure.m4a">x</a>'), ['A_100% Sure.m4a']);
  });

  test('lists a file once even when icon and name both link to it', () {
    expect(names('<a href="A_B.m4a"><img></a> <a href="A_B.m4a">A</a>'), [
      'A_B.m4a',
    ]);
  });

  test('songUri escapes special characters', () {
    final uri = songUri(base, 'A: B_What #1? 100%_feat C; D & E.m4a');
    expect(uri.pathSegments.last, 'A: B_What #1? 100%_feat C; D & E.m4a');
    expect(uri.hasQuery || uri.hasFragment, isFalse);
    expect('$uri', startsWith('https://example.com/my%20music/A%3A%20B'));
  });

  test('normalizeSourceUrl tidies addresses', () {
    String tidy(String s) => '${normalizeSourceUrl(s)}';
    expect(tidy(' example.com/music '), 'https://example.com/music/');
    expect(tidy('http://192.168.1.5:8080'), 'http://192.168.1.5:8080/');
    expect(
      tidy('https://example.com/music/index.html'),
      'https://example.com/music/',
    );
    expect(
      tidy('https://example.com/music/?C=N;O=D#x'),
      'https://example.com/music/',
    );
    expect(
      tidy('https://example.com/my music'),
      'https://example.com/my%20music/',
    );
    for (final bad in [
      '',
      '   ',
      'ftp://example.com/',
      'https://',
      'not an address',
    ]) {
      expect(() => normalizeSourceUrl(bad), throwsFormatException, reason: bad);
    }
  });

  test('utf-8 names survive a response without a charset', () {
    expect(names(utf8.decode(utf8.encode('<a href="Zoë_Å.m4a">x</a>'))), [
      'Zoë_Å.m4a',
    ]);
  });
}
