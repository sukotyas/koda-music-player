import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'data/collection.dart';
import 'data/json_file.dart';
import 'data/network.dart';
import 'data/settings.dart';
import 'downloads/downloads.dart';
import 'library/library.dart';
import 'player/koda_player.dart';
import 'player/media_controls.dart';

/// Everything the screens work with.
class Koda {
  Koda._({
    required this.settings,
    required this.network,
    required this.collection,
    required this.library,
    required this.downloads,
    required this.player,
  });

  final Settings settings;
  final Network network;
  final Collection collection;
  final Library library;
  final Downloads downloads;
  final KodaPlayer player;

  /// Opens the data in [folder].
  static Future<Koda> open(Directory folder, {Network? network}) async {
    JsonFile file(String name) => JsonFile(File(p.join(folder.path, name)));
    final client = http.Client();
    final settings = Settings(file('settings.json'));
    final connection = network ?? Network();
    final collection = Collection(
      file('collection.json'),
      file('history.json'),
    );
    final library = Library(file('library.json'), settings, client);
    final downloads = Downloads(
      file('downloads.json'),
      Directory(p.join(folder.path, 'songs')),
      settings,
      connection,
      client,
    );
    await Future.wait([
      settings.load(),
      connection.start(),
      collection.load(),
      library.load(),
    ]);
    await downloads.load();
    void keepDownloads() => library.keep(downloads.songSet);
    keepDownloads();
    downloads.addListener(keepDownloads);

    return Koda._(
      settings: settings,
      network: connection,
      collection: collection,
      library: library,
      downloads: downloads,
      player: KodaPlayer(settings, connection, downloads, collection),
    );
  }

  /// Sets up background playback and the system's media controls.
  Future<void> connectMediaControls(Directory artFolder) async {
    if (Platform.isWindows) return;
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    await AudioService.init(
      builder: () => MediaControls(player, artFolder),
      config: AudioServiceConfig(
        androidNotificationChannelId: 'com.koda.koda.playback',
        // Linux shows this as the name of the player.
        androidNotificationChannelName: Platform.isLinux ? 'Koda' : 'Playback',
        androidNotificationIcon: 'drawable/ic_notification',
        androidNotificationOngoing: true,
      ),
    );
  }

  /// Switches to another folder. Likes, playlists and downloads stay.
  Future<void> changeSource(Uri url) {
    if (url != settings.sourceUrl) {
      settings.sourceUrl = url;
      library.clear();
    }
    return library.refresh();
  }
}

class KodaScope extends InheritedWidget {
  const KodaScope({super.key, required this.koda, required super.child});

  final Koda koda;

  static Koda of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KodaScope>()!.koda;

  @override
  bool updateShouldNotify(KodaScope oldWidget) => koda != oldWidget.koda;
}

extension KodaContext on BuildContext {
  Koda get koda => KodaScope.of(this);
}
