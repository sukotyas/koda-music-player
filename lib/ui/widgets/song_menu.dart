import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../downloads/downloads.dart';
import '../../koda.dart';
import '../../library/song.dart';
import '../cover.dart';
import '../layout.dart';
import '../pages/collection_pages.dart';
import '../shell_controller.dart';
import '../theme.dart';
import 'playlist_dialogs.dart';

class SongAction {
  const SongAction(this.icon, this.label, this.run);
  final IconData icon;
  final String label;
  final VoidCallback run;
}

/// Everything that can be done with a song: a sheet on phones, and a menu at
/// [position] when there is room.
Future<void> showSongMenu(
  BuildContext context,
  Song song, {
  List<SongAction> extras = const [],
  Offset? position,
  VoidCallback? beforeNavigating,
}) async {
  final actions = [..._songActions(context, song, beforeNavigating), ...extras];
  final SongAction? chosen;
  if (isWide(context) && position != null) {
    final screen = MediaQuery.sizeOf(context);
    chosen = await showMenu<SongAction>(
      context: context,
      useRootNavigator: true,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        screen.width - position.dx,
        screen.height - position.dy,
      ),
      items: [
        for (final action in actions)
          PopupMenuItem(
            value: action,
            height: 42,
            child: Row(
              children: [
                Icon(action.icon, size: 20),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(action.label, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ),
      ],
    );
  } else {
    chosen = await showModalBottomSheet<SongAction>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Cover.song(song, size: 46),
                title: Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  song.artistLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Divider(height: 12),
              for (final action in actions)
                ListTile(
                  leading: Icon(action.icon),
                  title: Text(action.label),
                  onTap: () => Navigator.pop(context, action),
                ),
            ],
          ),
        ),
      ),
    );
  }
  chosen?.run();
}

List<SongAction> _songActions(
  BuildContext context,
  Song song,
  VoidCallback? beforeNavigating,
) {
  final koda = context.koda;
  final shell = context.shell;
  final messenger = ScaffoldMessenger.of(context);
  final name = song.fileName;
  final liked = koda.collection.isLiked(name);

  void say(String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  return [
    SongAction(Icons.playlist_play_rounded, 'Play next', () {
      koda.player.playNext(song);
      say('Playing next: ${song.title}');
    }),
    SongAction(Icons.queue_music_rounded, 'Add to queue', () {
      koda.player.addToQueue(song);
      say('Added to queue: ${song.title}');
    }),
    SongAction(Icons.playlist_add_rounded, 'Add to playlist…', () {
      if (context.mounted) unawaited(showAddToPlaylist(context, [name]));
    }),
    SongAction(
      liked ? Icons.heart_broken_outlined : Icons.favorite_border_rounded,
      liked ? 'Remove from Liked songs' : 'Add to Liked songs',
      () => koda.collection.toggleLike(name),
    ),
    switch (koda.downloads.status(name)) {
      DownloadStatus.none => SongAction(
        Icons.download_rounded,
        'Download',
        () => koda.downloads.start([name]),
      ),
      DownloadStatus.failed => SongAction(
        Icons.refresh_rounded,
        'Try download again (${koda.downloads.failure(name)})',
        () => koda.downloads.start([name]),
      ),
      DownloadStatus.done => SongAction(
        Icons.delete_outline_rounded,
        'Remove download',
        () => unawaited(koda.downloads.remove([name])),
      ),
      DownloadStatus.waiting || DownloadStatus.running => SongAction(
        Icons.close_rounded,
        'Cancel download',
        () => koda.downloads.cancel([name]),
      ),
    },
    for (final artist in song.allArtists)
      if (artist != Song.unknownArtist && koda.library.artist(artist) != null)
        SongAction(Icons.person_outline_rounded, 'Go to $artist', () {
          beforeNavigating?.call();
          shell.open(ArtistPage(artist), name: 'artist/$artist');
        }),
  ];
}

/// The accent-colored round play button.
class PlayButton extends StatelessWidget {
  const PlayButton({
    super.key,
    required this.onPressed,
    this.playing = false,
    this.busy = false,
    this.size = 52,
  });

  final VoidCallback? onPressed;
  final bool playing;
  final bool busy;
  final double size;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      IconButton.filled(
        tooltip: playing ? 'Pause' : 'Play',
        style: IconButton.styleFrom(
          fixedSize: Size.square(size),
          padding: EdgeInsets.zero,
          backgroundColor: KodaColors.accent,
          foregroundColor: KodaColors.onAccent,
          disabledBackgroundColor: KodaColors.line,
        ),
        iconSize: size * 0.58,
        icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
        onPressed: onPressed,
      ),
      if (busy)
        IgnorePointer(
          child: SizedBox.square(
            dimension: size - 4,
            child: const CircularProgressIndicator(
              strokeWidth: 2.5,
              color: KodaColors.onAccent,
            ),
          ),
        ),
    ],
  );
}
