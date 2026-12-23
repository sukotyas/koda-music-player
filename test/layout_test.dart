// Opens every screen at many window sizes. Anything that overflows or throws
// while being laid out fails the test.

import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:koda/data/network.dart';
import 'package:koda/koda.dart';
import 'package:koda/ui/app.dart';
import 'package:koda/ui/now_playing.dart';
import 'package:koda/ui/widgets/song_tile.dart';
import 'package:material_ui/material_ui.dart';

import '../tool/fake_server.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  JustAudioPlatform.instance = _SilentAudio();

  late Directory folder;
  late Koda koda;

  Future<void> open(WidgetTester tester, Size size, double textScale) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    await tester.runAsync(() async {
      folder = await Directory.systemTemp.createTemp('koda_layout');
      final rows = [
        for (final (i, name) in fakeSongs.indexed)
          '"${name.replaceAll('"', r'\"')}":"2026-01-${'${i % 28 + 1}'.padLeft(2, '0')}T00:00:00Z"',
      ];
      await File('${folder.path}/library.json')
          .writeAsString('{"songs":{${rows.join(',')}}}');
      await File('${folder.path}/settings.json')
          .writeAsString('{"sourceUrl":"http://localhost:1/"}');
      koda = await Koda.open(
        folder,
        network: Network.fixed([ConnectivityResult.wifi]),
      );
    });
    final names = koda.library.songs.map((s) => s.fileName).toList();
    koda.collection
      ..createPlaylist('A playlist with quite a long name for a sidebar', names)
      ..toggleLike(names[3])
      ..toggleLike(names[5])
      ..toggleLike('Gone Artist_Gone Song.m4a')
      ..recordStarted(names[1])
      ..recordStarted(names[2])
      ..recordListened(names[1])
      ..recordListened(names[1]);
    addTearDown(() async {
      koda.player.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await folder.delete(recursive: true);
    });
    await tester.pumpWidget(KodaApp(koda));
    await settle(tester);
  }

  const sizes = {
    'small phone': Size(320, 568),
    'phone': Size(390, 844),
    'phone on its side': Size(844, 390),
    'tablet': Size(768, 1024),
    'smallest Mac window': Size(400, 560),
    'desktop': Size(1180, 760),
  };

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    for (final textScale in [1.0, 1.6]) {
      testWidgets('$name, text at $textScale', (tester) async {
        await open(tester, size, textScale);
        final wide = size.width >= 760 && size.height >= 480;
        expect(find.byType(PlayerBar), wide ? findsOneWidget : findsNothing);
        expect(find.text('Recently played'), findsOneWidget);

        Future<void> tap(Finder finder) async {
          await tester.tap(finder.hitTestable().first);
          await settle(tester);
        }

        Future<void> reveal(Finder finder) async {
          final list = find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .hitTestable()
              .first;
          for (
            var i = 0;
            i < 40 && finder.hitTestable().evaluate().isEmpty;
            i++
          ) {
            await tester.drag(list, const Offset(0, -60));
            await settle(tester);
          }
        }

        // The longest title, playing.
        final longest = koda.library.songs.reduce(
          (a, b) => a.title.length > b.title.length ? a : b,
        );
        await tester.runAsync(
          () =>
              koda.player.playSongs([longest, ...koda.library.songs], start: 0),
        );
        await settle(tester);

        await tap(find.text('Search'));
        await tester.enterText(find.byType(TextField), 'a');
        await settle(tester);
        expect(find.byType(SongTile), findsWidgets);

        if (!wide) await tap(find.text('Library'));
        for (final page in [
          'All songs',
          'Artists',
          'Liked songs',
          'Downloads',
        ]) {
          if (!wide) await reveal(find.text(page));
          await tap(find.text(page));
          if (page == 'All songs') {
            final menu = find.byTooltip(
              'More for ${koda.library.songs.first.title}',
            );
            await reveal(menu);
            await tap(menu);
            expect(find.text('Play next'), findsOneWidget);
            await tester.tapAt(const Offset(4, 4));
            await settle(tester);
          }
          if (!wide) await tap(find.byTooltip('Back'));
        }

        final playlist = find.textContaining('A playlist with');
        if (!wide) await reveal(playlist);
        await tap(playlist);
        expect(find.byTooltip('Playlist options'), findsOneWidget);

        if (wide) {
          await tap(find.byTooltip('Show queue'));
          expect(find.text('Next up'), findsOneWidget);
          await tap(find.text('Settings'));
        } else {
          await tap(find.byType(MiniPlayer));
          expect(find.byTooltip('Close player'), findsOneWidget);
          await tap(find.byTooltip('Queue'));
          expect(find.text('Next up'), findsOneWidget);
          await tester.tapAt(const Offset(4, 4));
          await settle(tester);
          await tap(find.byTooltip('Close player'));
          await tap(find.text('Home'));
          await tap(find.byTooltip('Settings'));
        }
        expect(find.text('Music folder'), findsOneWidget);
      });
    }
  }

  testWidgets('space plays and pauses, except while typing', (tester) async {
    await open(tester, const Size(1180, 760), 1);
    await tester.runAsync(
      () => koda.player.playSongs(koda.library.songs, start: 0),
    );
    await settle(tester);
    expect(koda.player.playing, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await settle(tester);
    expect(koda.player.playing, isFalse);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await settle(tester);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await settle(tester);
    expect(koda.player.playing, isFalse);
  }, skip: !Platform.isMacOS);

  testWidgets('Home keeps its counts up to date', (tester) async {
    final blocked = HttpOverrides.current;
    HttpOverrides.global = null; // Widget tests have no network by default.
    addTearDown(() => HttpOverrides.global = blocked);
    await open(tester, const Size(1180, 760), 1);
    Finder count(String button, String songs) => find.descendant(
      of: find.ancestor(of: find.text(button), matching: find.byType(InkWell)),
      matching: find.text(songs),
    );
    expect(count('Shuffle all', '3 songs'), findsNothing);

    await tester.runAsync(() async {
      final song = Uint8List(8);
      final server = await FakeServer.start({
        for (final title in ['One', 'Two', 'Three']) 'A_$title.m4a': song,
      });
      await koda.changeSource(server.nginx);
      await server.stop();
    });
    await settle(tester);
    expect(koda.library.error, isNull);
    expect(count('Shuffle all', '3 songs'), findsOneWidget);
    // Liked songs that left the server still count: they are listed, greyed out.
    expect(count('Liked songs', '3 songs'), findsOneWidget);
    koda.collection.toggleLike('A_One.m4a');
    await settle(tester);
    expect(count('Liked songs', '4 songs'), findsOneWidget);
  });

  testWidgets('making a playlist while music plays', (tester) async {
    await open(tester, const Size(1180, 760), 1);
    await tester.runAsync(
      () => koda.player.playSongs(koda.library.songs, start: 0),
    );
    await tester.tap(find.byTooltip('New playlist'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Road');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.enterText(find.byType(TextField), 'Road trip');
    await settle(tester);
    await tester.tap(find.text('Create'));
    await settle(tester);
    expect(koda.collection.playlists.map((p) => p.name), contains('Road trip'));
    expect(find.text('Road trip'), findsWidgets);
    expect(koda.player.playing, isTrue);
  });

  testWidgets('pages stay open when the window changes layout', (tester) async {
    await open(tester, const Size(1180, 760), 1);
    await tester.tap(find.text('Downloads'));
    await settle(tester);
    expect(
      find.textContaining('Download songs or whole playlists'),
      findsOneWidget,
    );
    tester.view.physicalSize = const Size(390, 844);
    await settle(tester);
    expect(
      find.textContaining('Download songs or whole playlists'),
      findsOneWidget,
    );
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}

/// Like pumpAndSettle, but fine with progress indicators that never rest.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// An audio engine that accepts everything and plays nothing.
class _SilentAudio extends JustAudioPlatform {
  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async =>
      _SilentPlayer(request.id);
  @override
  Future<DisposePlayerResponse> disposePlayer(
    DisposePlayerRequest request,
  ) async => DisposePlayerResponse();
  @override
  Future<DisposeAllPlayersResponse> disposeAllPlayers(
    DisposeAllPlayersRequest request,
  ) async => DisposeAllPlayersResponse();
}

class _SilentPlayer extends AudioPlayerPlatform {
  _SilentPlayer(super.id);
  final _events = StreamController<PlaybackEventMessage>.broadcast();

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => _events.stream;

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    const duration = Duration(minutes: 3, seconds: 21);
    _events.add(
      PlaybackEventMessage(
        processingState: ProcessingStateMessage.ready,
        updateTime: DateTime.now(),
        updatePosition: Duration.zero,
        bufferedPosition: const Duration(minutes: 1),
        duration: duration,
        icyMetadata: null,
        currentIndex: 0,
        androidAudioSessionId: null,
      ),
    );
    return LoadResponse(duration: duration);
  }

  @override
  Future<PlayResponse> play(PlayRequest request) async => PlayResponse();
  @override
  Future<PauseResponse> pause(PauseRequest request) async => PauseResponse();
  @override
  Future<SeekResponse> seek(SeekRequest request) async => SeekResponse();
  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest request) async =>
      SetVolumeResponse();
  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest request) async =>
      SetSpeedResponse();
  @override
  Future<SetPitchResponse> setPitch(SetPitchRequest request) async =>
      SetPitchResponse();
  @override
  Future<SetSkipSilenceResponse> setSkipSilence(
    SetSkipSilenceRequest request,
  ) async => SetSkipSilenceResponse();
  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest request) async =>
      SetLoopModeResponse();
  @override
  Future<SetShuffleModeResponse> setShuffleMode(
    SetShuffleModeRequest request,
  ) async => SetShuffleModeResponse();
  @override
  Future<SetShuffleOrderResponse> setShuffleOrder(
    SetShuffleOrderRequest request,
  ) async => SetShuffleOrderResponse();
  @override
  Future<ConcatenatingInsertAllResponse> concatenatingInsertAll(
    ConcatenatingInsertAllRequest request,
  ) async => ConcatenatingInsertAllResponse();
  @override
  Future<ConcatenatingRemoveRangeResponse> concatenatingRemoveRange(
    ConcatenatingRemoveRangeRequest request,
  ) async => ConcatenatingRemoveRangeResponse();
  @override
  Future<DisposeResponse> dispose(DisposeRequest request) async =>
      DisposeResponse();
}
