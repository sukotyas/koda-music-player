// A stand-in for the real music server, for development and tests.
//
//   dart run tool/fake_server.dart            # port 8787
//
//   http://localhost:8787/nginx/    listing the way nginx writes it
//   http://localhost:8787/apache/   listing the way Apache writes it
//
// On first run it makes the songs: short generated melodies, saved as .m4a in
// tool/fake_music. That step uses `afconvert`, which comes with macOS.

// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const fakeSongs = [
  'Marlow Finch_Paper Lanterns.m4a',
  'Marlow Finch_Slow Harbour.m4a',
  'Marlow Finch_Nine Windows_feat Isa Okonjo.m4a',
  'Marlow Finch_Salt.m4a',
  'Isa Okonjo_Goldenrod.m4a',
  'Isa Okonjo_Carry the Weather_feat Marlow Finch; Teo Varga.m4a',
  'Isa Okonjo_Afterimage.m4a',
  'Teo Varga_Kilometre Zero.m4a',
  'Teo Varga_Night Bus.m4a',
  'Teo Varga_Copper Wire_feat Nova, The Drifter; Isa Okonjo.m4a',
  'Nova, The Drifter_Satellite Motel.m4a',
  'Nova, The Drifter_Low Orbit.m4a',
  'Zoë Ågren_Midnattssol.m4a',
  'Zoë Ågren_Fjäril.m4a',
  'ZOE AGREN_Fjäril (Live).m4a',
  'Hollis & Wren_Two Chairs.m4a',
  "Hollis & Wren_Don't Wake the House.m4a",
  'Hollis & Wren_What Now?.m4a',
  'Sana Mirza; Teo Varga_Parallel Lines.m4a',
  'Sana Mirza_100% Certain.m4a',
  'Sana Mirza_Track #4.m4a',
  'Sana Mirza_1+1.m4a',
  '森田 遥_夜明けの電車.m4a',
  '森田 遥_海鳴り_feat Zoë Ågren.m4a',
  'The Understudies_Curtain_Call.m4a',
  'The Understudies_Encore ft. Sana Mirza.m4a',
  'The Understudies_Third Row_ft. Sana Mirza.m4a',
  'The Understudies_A Very Long Song Title That Keeps Going Well Past the '
      'Point Where Any Sensible Listing Would Cut It Off_feat Marlow Finch; '
      'Isa Okonjo; Teo Varga; Nova, The Drifter.m4a',
  'Untitled Demo.m4a',
  'Dune Radio_Static Bloom.M4A',
  'Dune Radio_Long Wave.m4a',
  'Dune Radio_Broken File.m4a',
];

/// Listed, but not real audio. Shows how Koda copes with a damaged upload.
const brokenSong = 'Dune Radio_Broken File.m4a';

class FakeServer {
  FakeServer._(this._server, this._songs) {
    _server.listen(_handle);
  }

  static Future<FakeServer> start(
    Map<String, Uint8List> songs, {
    int port = 0,
  }) async {
    final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
    return FakeServer._(server, {...songs});
  }

  final HttpServer _server;
  final Map<String, Uint8List> _songs;

  /// Names requested so far, in order.
  final List<String> requests = [];

  /// Holds back this much time between chunks, to imitate a slow connection.
  Duration chunkDelay = Duration.zero;

  /// When set, every request gets this status.
  int? failWith;

  int get port => _server.port;
  Uri get nginx => Uri.parse('http://localhost:$port/nginx/');
  Uri get apache => Uri.parse('http://localhost:$port/apache/');

  void remove(String name) => _songs.remove(name);
  Future<void> stop() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      final segments = request.uri.pathSegments;
      final name = segments.length == 2 ? segments[1] : null;
      if (failWith case final status?) {
        response.statusCode = status;
      } else if (name == '' && segments[0] == 'nginx') {
        _html(response, _nginxListing());
      } else if (name == '' && segments[0] == 'apache') {
        _html(response, _apacheListing());
      } else if (_songs[name] case final bytes?) {
        requests.add(name!);
        await _send(request, bytes);
      } else {
        response.statusCode = HttpStatus.notFound;
      }
      await response.close();
    } on Object {
      // The app hung up, for example because the user skipped the song.
    }
  }

  void _html(HttpResponse response, String body) {
    response.headers.contentType = ContentType.html; // no charset, like nginx
    response.add(utf8.encode(body));
  }

  Future<void> _send(HttpRequest request, Uint8List bytes) async {
    final response = request.response;
    response.headers
      ..contentType = ContentType('audio', 'mp4')
      ..set(HttpHeaders.acceptRangesHeader, 'bytes');
    var start = 0;
    var end = bytes.length - 1;
    final range = RegExp(r'^bytes=(\d*)-(\d*)$')
        .firstMatch(request.headers.value(HttpHeaders.rangeHeader) ?? '');
    if (range != null) {
      if (range[1]!.isEmpty) {
        start = max(0, bytes.length - int.parse(range[2]!));
      } else {
        start = int.parse(range[1]!);
        if (range[2]!.isNotEmpty) end = min(end, int.parse(range[2]!));
      }
      if (start > end) {
        response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        return;
      }
      response.statusCode = HttpStatus.partialContent;
      response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-$end/${bytes.length}',
      );
    }
    response.contentLength = end - start + 1;
    if (request.method == 'HEAD') return;
    const chunk = 32 * 1024;
    for (var at = start; at <= end; at += chunk) {
      response.add(bytes.sublist(at, min(at + chunk, end + 1)));
      if (chunkDelay > Duration.zero) {
        await response.flush();
        await Future<void>.delayed(chunkDelay);
      }
    }
  }

  List<(String, DateTime)> get _dated => [
    for (final (i, name) in _songs.keys.indexed)
      (name, DateTime.utc(2026, 1 + i % 12, 1 + i % 28, 9, 30)),
  ];

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  static String _two(int n) => '$n'.padLeft(2, '0');

  String _nginxListing() {
    final rows = StringBuffer();
    for (final (name, d) in _dated) {
      final shown = name.length > 50 ? '${name.substring(0, 47)}..>' : name;
      rows.writeln(
        '<a href="${Uri.encodeComponent(name)}">${htmlEscape.convert(shown)}</a>'
        '${' ' * (51 - shown.length)}${_two(d.day)}-${_months[d.month - 1]}-'
        '${d.year} ${_two(d.hour)}:${_two(d.minute)}  ${_songs[name]!.length}',
      );
    }
    return '<html>\r\n<head><title>Index of /nginx/</title></head>\r\n<body>\r\n'
        '<h1>Index of /nginx/</h1><hr><pre><a href="../">../</a>\r\n'
        '$rows</pre><hr></body>\r\n</html>\r\n';
  }

  String _apacheListing() {
    final rows = StringBuffer();
    for (final (name, d) in _dated) {
      final shown = name.length > 23 ? '${name.substring(0, 20)}..>' : name;
      // Apache leaves & and ; readable in links and HTML-escapes them instead.
      final href = htmlEscape.convert(
        Uri.encodeComponent(name).replaceAll('%26', '&').replaceAll('%3B', ';'),
      );
      rows.writeln(
        '<tr><td valign="top"><img src="/icons/unknown.gif" alt="[   ]"></td>'
        '<td><a href="$href">${htmlEscape.convert(shown)}</a></td>'
        '<td align="right">${d.year}-${_two(d.month)}-${_two(d.day)} '
        '${_two(d.hour)}:${_two(d.minute)}  </td><td align="right">1.2M</td>'
        '<td>&nbsp;</td></tr>',
      );
    }
    return '<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 3.2 Final//EN">\n<html>\n'
        '<head><title>Index of /apache</title></head>\n<body>\n'
        '<h1>Index of /apache</h1>\n<table>\n'
        '<tr><th><a href="?C=N;O=D">Name</a></th>'
        '<th><a href="?C=M;O=A">Last modified</a></th></tr>\n'
        '<tr><td><a href="/">Parent Directory</a></td></tr>\n'
        '$rows</table>\n</body></html>\n';
  }
}

/// A short plucked melody, different for every [seed].
Uint8List _melody(int seed, int seconds) {
  const rate = 22050;
  final random = Random(seed);
  const scale = [0, 2, 4, 7, 9, 12, 14, 16];
  final root = 174.6 * pow(2, random.nextInt(8) / 12);
  final beat = 0.24 + random.nextDouble() * 0.2;
  final total = rate * seconds;
  final samples = Float64List(total);
  for (var t = 0.0; t < seconds - 0.5; t += beat) {
    final frequency = root * pow(2, scale[random.nextInt(scale.length)] / 12);
    final start = (t * rate).round();
    final length = (rate * 1.1).round();
    for (var i = 0; i < length && start + i < total; i++) {
      final time = i / rate;
      samples[start + i] +=
          (sin(2 * pi * frequency * time) +
              0.35 * sin(4 * pi * frequency * time)) *
          exp(-4.5 * time) *
          0.16;
    }
  }
  final wav = ByteData(44 + total * 2);
  void ascii(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      wav.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  wav.setUint32(4, 36 + total * 2, Endian.little);
  ascii(8, 'WAVEfmt ');
  wav.setUint32(16, 16, Endian.little);
  wav.setUint16(20, 1, Endian.little);
  wav.setUint16(22, 1, Endian.little);
  wav.setUint32(24, rate, Endian.little);
  wav.setUint32(28, rate * 2, Endian.little);
  wav.setUint16(32, 2, Endian.little);
  wav.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  wav.setUint32(40, total * 2, Endian.little);
  for (var i = 0; i < total; i++) {
    final value = (samples[i].clamp(-1.0, 1.0) * 32000).round();
    wav.setInt16(44 + i * 2, value, Endian.little);
  }
  return wav.buffer.asUint8List();
}

Future<Map<String, Uint8List>> loadOrMakeSongs(Directory folder) async {
  await folder.create(recursive: true);
  final songs = <String, Uint8List>{};
  for (final (i, name) in fakeSongs.indexed) {
    // Numbered files, because some of the names aren't valid on every disk.
    final file = File('${folder.path}/$i.m4a');
    if (!await file.exists()) {
      if (name == brokenSong) {
        await file.writeAsBytes(List.filled(20000, 7));
      } else {
        final wav = File('${folder.path}/$i.wav');
        await wav.writeAsBytes(_melody(i + 1, 20 + i % 5 * 8));
        final result = await Process.run('afconvert', [
          '-f', 'm4af', '-d', 'aac', '-b', '64000', wav.path, file.path, //
        ]);
        await wav.delete();
        if (result.exitCode != 0) throw StateError('${result.stderr}');
      }
    }
    songs[name] = await file.readAsBytes();
  }
  return songs;
}

Future<void> main(List<String> args) async {
  final port = args.isEmpty ? 8787 : int.parse(args.first);
  final folder = Directory.fromUri(Platform.script.resolve('fake_music'));
  final server = await FakeServer.start(
    await loadOrMakeSongs(folder),
    port: port,
  );
  print('Listening:\n  ${server.nginx}\n  ${server.apache}');
}
