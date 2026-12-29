// Drives the real app with the real audio engine. Start the server first:
//
//   dart run tool/fake_server.dart
//   flutter test integration_test/app_test.dart -d macos
//
// On an Android emulator the computer is at another address:
//
//   ... --dart-define=KODA_TEST_HOST=10.0.2.2

import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:koda/data/network.dart';
import 'package:koda/koda.dart';
import 'package:koda/library/song.dart';
import 'package:koda/player/audio_engine.dart';
import 'package:koda/player/play_queue.dart';
import 'package:koda/ui/app.dart';
import 'package:koda/ui/widgets/song_tile.dart';
import 'package:material_ui/material_ui.dart';

const _host = String.fromEnvironment(
  'KODA_TEST_HOST',
  defaultValue: 'localhost',
);
const _source = 'http://$_host:8787/nginx/';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  prepareAudioEngine();
  late Directory folder;
  late Network network;
  late Koda koda;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('koda_app_test');
    network = Network.fixed([ConnectivityResult.wifi]);
    koda = await Koda.open(folder, network: network);
    koda.player.setVolume(0);
  });
  tearDown(() async {
    await koda.player.stop();
    koda.player.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await folder.delete(recursive: true);
  });

  Future<void> until(
    String what,
    bool Function() ready, {
    int seconds = 10,
  }) async {
    final limit = DateTime.now().add(Duration(seconds: seconds));
    while (!ready()) {
      if (DateTime.now().isAfter(limit)) fail('Timed out waiting for: $what');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  Future<void> loadLibrary() async {
    await koda.changeSource(Uri.parse(_source));
    expect(koda.library.error, isNull);
  }

  List<Song> songs(List<String> titles) => [
    for (final title in titles)
      koda.library.songs.firstWhere((s) => s.title == title),
  ];

  /// Playing for real: the position moves.
  Future<void> untilHeard(String title) => until('hearing $title', () {
    final player = koda.player;
    return player.song?.title == title &&
        player.playing &&
        player.position > const Duration(milliseconds: 150);
  });

  Future<void> skipToEnd() async {
    await koda.player.seek(
      koda.player.duration! - const Duration(milliseconds: 900),
    );
  }

  test('plays through the queue by itself, then stops', () async {
    await loadLibrary();
    final list = songs(['Salt', 'Goldenrod', 'Night Bus']);
    await koda.player.playSongs(list, start: 0, shuffle: false);
    await untilHeard('Salt');
    expect(koda.player.duration!.inSeconds, greaterThan(10));
    await skipToEnd();
    await untilHeard('Goldenrod');
    await skipToEnd();
    await untilHeard('Night Bus');
    expect(koda.player.upcoming, isEmpty);
    await skipToEnd();
    await until('stopping', () => !koda.player.playing);
    expect(koda.player.song!.title, 'Night Bus');
    await koda.player.play();
    await untilHeard('Night Bus');
    expect(koda.collection.recent.take(3), [
      for (final s in list.reversed) s.fileName,
    ]);
  });

  test('plays again when asked the moment the queue ends', () async {
    await loadLibrary();
    await koda.player.playSongs(songs(['Salt']), start: 0);
    for (var i = 0; i < 5; i++) {
      await untilHeard('Salt');
      await skipToEnd();
      await until('stopping', () => !koda.player.playing);
      await koda.player.play();
      // For a moment the position is still that of the end.
      await until(
        'starting over',
        () => koda.player.position < const Duration(seconds: 5),
      );
    }
    await untilHeard('Salt');
  });

  test('changes to the queue apply to what plays next', () async {
    await loadLibrary();
    final player = koda.player;
    await player.playSongs(
      songs(['Salt', 'Goldenrod']),
      start: 0,
      shuffle: false,
    );
    await untilHeard('Salt');
    player.playNext(songs(['Track #4']).single);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    player.playNext(songs(['100% Certain']).single);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await skipToEnd();
    await untilHeard('100% Certain');
    player.removeFromQueue(player.upcoming.first);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await skipToEnd();
    await untilHeard('Goldenrod');
  });

  test('repeats one song, or the whole queue', () async {
    await loadLibrary();
    final player = koda.player;
    await player.playSongs(
      songs(['Salt', 'Goldenrod']),
      start: 0,
      shuffle: false,
    );
    await untilHeard('Salt');
    player.setRepeat(QueueRepeat.one);
    await skipToEnd();
    await until(
      'starting over',
      () => player.position < const Duration(seconds: 3),
    );
    await untilHeard('Salt');
    player.setRepeat(QueueRepeat.all);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await skipToEnd();
    await untilHeard('Goldenrod');
    await skipToEnd();
    await untilHeard('Salt');
  });

  test('next and previous', () async {
    await loadLibrary();
    final player = koda.player;
    await player.playSongs(
      songs(['Salt', 'Goldenrod']),
      start: 0,
      shuffle: false,
    );
    await untilHeard('Salt');
    await player.next();
    await untilHeard('Goldenrod');
    await player.next();
    expect(player.song!.title, 'Goldenrod');
    await player.seek(const Duration(seconds: 6));
    await player.previous();
    await until(
      'restarting',
      () => player.position < const Duration(seconds: 2),
    );
    expect(player.song!.title, 'Goldenrod');
    await player.previous();
    await untilHeard('Salt');
  });

  test('skips a broken song on the way, and says so', () async {
    await loadLibrary();
    final messages = <String>[];
    koda.player.messages.listen(messages.add);
    await koda.player.playSongs(
      songs(['Salt', 'Broken File', 'Goldenrod']),
      start: 0,
      shuffle: false,
    );
    await untilHeard('Salt');
    await skipToEnd();
    await untilHeard('Goldenrod');
    expect(messages, ["Couldn't play “Broken File”."]);
    expect(koda.collection.recent, [
      for (final s in songs(['Goldenrod', 'Salt'])) s.fileName,
    ]);
  });

  test('a broken song picked by hand stops with a message', () async {
    await loadLibrary();
    final message = koda.player.messages.first;
    await koda.player.playSongs(
      songs(['Broken File', 'Salt']),
      start: 0,
      shuffle: false,
    );
    expect(await message, contains('Broken File'));
    expect(koda.player.playing, isFalse);
    expect(koda.player.song!.title, 'Broken File');
    await koda.player.next();
    await untilHeard('Salt');
  });

  test(
    'songs that are gone, or a server that is, stop with a message',
    () async {
      await loadLibrary();
      Future<void> expectMessage(String fileName) async {
        final song = Song.fromFileName(fileName);
        final message = koda.player.messages.first;
        await koda.player.playSongs([song], start: 0);
        expect(
          await message.timeout(const Duration(seconds: 15)),
          "Couldn't play “${song.title}”.",
        );
        expect(koda.player.playing, isFalse);
      }

      await expectMessage('Nobody_Gone.m4a');
      await expectMessage("Nobody_Isn't 100% Hér #4?.m4a");
      await expectMessage('森田 遥_消えた歌.m4a');
      koda.settings.sourceUrl = Uri.parse('http://$_host:1/');
      await expectMessage('Nobody_Unreachable.m4a');

      koda.settings.sourceUrl = Uri.parse(_source);
      await koda.player.playSongs(songs(['Salt']), start: 0);
      await untilHeard('Salt');
    },
  );

  test('odd filenames play', () async {
    await loadLibrary();
    for (final title in [
      'What Now?',
      '1+1',
      '夜明けの電車',
      'Copper Wire',
      'Static Bloom',
    ]) {
      await koda.player.playSongs(songs([title]), start: 0);
      await untilHeard(title);
    }
  });

  test('offline: plays downloads and skips the rest', () async {
    await loadLibrary();
    final list = songs(['Salt', 'Goldenrod', 'What Now?']);
    koda.downloads.start([list[0].fileName, list[2].fileName]);
    await until('downloads', () => koda.downloads.songs.length == 2);

    network.update([ConnectivityResult.none]);
    final messages = <String>[];
    koda.player.messages.listen(messages.add);
    await koda.player.playSongs(list, start: 0, shuffle: false);
    await untilHeard('Salt');
    await skipToEnd();
    await untilHeard('What Now?');
    expect(messages, ["You're offline and “Goldenrod” isn't downloaded."]);
  });

  test('streams a downloaded song whose file has disappeared', () async {
    await loadLibrary();
    final list = songs(['Salt', 'Goldenrod']);
    koda.downloads.start([for (final song in list) song.fileName]);
    await until('downloads', () => koda.downloads.songs.length == 2);
    await Directory('${folder.path}/songs').delete(recursive: true);

    final messages = <String>[];
    koda.player.messages.listen(messages.add);
    await koda.player.playSongs(list, start: 0, shuffle: false);
    await untilHeard('Salt');
    await skipToEnd();
    await untilHeard('Goldenrod');
    expect(messages, isEmpty);
    expect(koda.downloads.songs, isEmpty);
  });

  testWidgets('from first launch to playing a song', (tester) async {
    await tester.pumpWidget(KodaApp(koda));
    expect(find.text('Where is your music?'), findsOneWidget);

    // Real typing only works while the test's window is the active one.
    void fill(String text) =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text =
            text;

    Future<void> pumpUntil(Finder finder) async {
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (finder.evaluate().isNotEmpty) {
          // Let animations finish, so that taps land where they should.
          await tester.pump(const Duration(milliseconds: 500));
          return;
        }
      }
      final shown = [
        for (final text in tester.widgetList<Text>(find.byType(Text)))
          text.data ?? '',
      ];
      fail('Never appeared: $finder\nOn screen: $shown');
    }

    fill('http://$_host:8787/nope');
    await tester.tap(find.text('Open folder'));
    await pumpUntil(find.textContaining('error 404'));

    fill(_source);
    await tester.tap(find.text('Open folder'));
    await pumpUntil(find.text('Newly added'));

    await tester.tap(find.text('Search').first);
    await tester.pump(const Duration(milliseconds: 300));
    fill('isa gold');
    await pumpUntil(find.byType(SongTile));
    await tester.tap(find.byType(SongTile));
    await untilHeard('Goldenrod');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Goldenrod'), findsAtLeast(2));
    expect(tester.takeException(), isNull);
  });
}
