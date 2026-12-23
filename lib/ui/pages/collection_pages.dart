import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/collection.dart';
import '../../downloads/downloads.dart';
import '../../koda.dart';
import '../../library/song.dart';
import '../cover.dart';
import '../layout.dart';
import '../theme.dart';
import '../widgets/playlist_dialogs.dart';
import '../widgets/song_menu.dart';
import '../widgets/song_tile.dart';

/// A titled list of songs with play, shuffle and download buttons. Every list
/// in Koda is one of these.
class SongListPage extends StatelessWidget {
  const SongListPage({
    super.key,
    required this.title,
    required this.cover,
    required this.songs,
    required this.emptyMessage,
    this.subtitle,
    this.actions = const [],
    this.belowHeader,
    this.extrasFor,
    this.onReorder,
    this.canDownload = true,
    this.onRefresh,
  });

  final String title;
  final Widget cover;
  final List<Song> songs;
  final String emptyMessage;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? belowHeader;
  final List<SongAction> Function(Song song)? extrasFor;
  final void Function(int from, int to)? onReorder;
  final bool canDownload;
  final RefreshCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final koda = context.koda;
    final margin = pageMargin(context);

    void play({int? start, bool? shuffle}) {
      final playable = songs
          .where((s) => koda.library.song(s.fileName) != null)
          .toList();
      final at = start == null ? null : playable.indexOf(songs[start]);
      unawaited(koda.player.playSongs(playable, start: at, shuffle: shuffle));
    }

    Widget tile(int i) => SongTile(
      key: ValueKey(songs[i].fileName),
      song: songs[i],
      onPlay: () => play(start: i),
      menuExtras: extrasFor?.call(songs[i]) ?? const [],
      trailing: onReorder == null
          ? null
          : ReorderableDragStartListener(
              index: i,
              child: const MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(
                    Icons.drag_handle_rounded,
                    semanticLabel: 'Drag to reorder',
                  ),
                ),
              ),
            ),
    );

    final content = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: _Header(
            title: title,
            subtitle: subtitle ?? countSongs(songs.length),
            cover: cover,
            buttons: [
              if (songs.isNotEmpty) ...[
                PlayButton(onPressed: play),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Shuffle',
                  iconSize: 26,
                  icon: const Icon(Icons.shuffle_rounded),
                  onPressed: () => play(shuffle: true),
                ),
                if (canDownload) DownloadAllButton(songs),
              ],
              ...actions,
            ],
          ),
        ),
        if (belowHeader != null) SliverToBoxAdapter(child: belowHeader),
        if (songs.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: margin, vertical: 24),
              child: Text(
                emptyMessage,
                style: Theme.of(context).textTheme.bodyMedium!
                    .copyWith(color: KodaColors.muted),
              ),
            ),
          )
        else if (onReorder case final onReorder?)
          SliverReorderableList(
            itemCount: songs.length,
            itemExtent: SongTile.heightIn(context),
            onReorderItem: onReorder,
            itemBuilder: (context, i) => Material(
              key: ValueKey(songs[i].fileName),
              type: MaterialType.transparency,
              child: tile(i),
            ),
          )
        else
          SliverFixedExtentList.builder(
            itemCount: songs.length,
            itemExtent: SongTile.heightIn(context),
            itemBuilder: (context, i) => tile(i),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
    return Material(
      color: KodaColors.background,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Stays in place, however long the list is.
            const PageBackButton(),
            Expanded(
              child: onRefresh == null
                  ? content
                  : RefreshIndicator(onRefresh: onRefresh!, child: content),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.subtitle,
    required this.cover,
    required this.buttons,
  });

  final String title;
  final String subtitle;
  final Widget cover;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final wide = isWide(context);
    final margin = pageMargin(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(margin, 4, margin, 16),
          child: Row(
            children: [
              SizedBox.square(dimension: wide ? 148 : 104, child: cover),
              SizedBox(width: wide ? 24 : 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: wide ? text.headlineLarge : text.headlineSmall,
                    ),
                    const SizedBox(height: 6),
                    Text(subtitle, style: text.bodySmall),
                    if (wide) ...[
                      const SizedBox(height: 14),
                      Row(children: buttons),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        if (!wide && buttons.isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(margin, 0, margin, 8),
            child: Row(children: buttons),
          ),
      ],
    );
  }
}

/// A back button, or the same amount of space on a tab's first page.
class PageBackButton extends StatelessWidget {
  const PageBackButton({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: Padding(
      padding: EdgeInsets.only(left: pageMargin(context) - 12),
      child: ModalRoute.of(context)?.isFirst ?? true
          ? null
          : IconButton(
              tooltip: 'Back',
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () => Navigator.pop(context),
            ),
    ),
  );
}

/// Downloads every song in a list, and shows how that is going.
class DownloadAllButton extends StatelessWidget {
  const DownloadAllButton(this.songs, {super.key});
  final List<Song> songs;

  @override
  Widget build(BuildContext context) {
    final koda = context.koda;
    final downloads = koda.downloads;
    return ListenableBuilder(
      listenable: downloads,
      builder: (context, _) {
        final names = [
          for (final song in songs)
            if (koda.library.song(song.fileName) != null) song.fileName,
        ];
        var done = 0;
        var busy = 0;
        for (final name in names) {
          switch (downloads.status(name)) {
            case DownloadStatus.done:
              done++;
            case DownloadStatus.waiting || DownloadStatus.running:
              busy++;
            case DownloadStatus.none || DownloadStatus.failed:
              break;
          }
        }
        if (names.isEmpty) return const SizedBox.shrink();

        if (busy > 0) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  IgnorePointer(
                    child: SizedBox.square(
                      dimension: 30,
                      child: CircularProgressIndicator(
                        value: done / names.length,
                        strokeWidth: 3,
                        backgroundColor: KodaColors.line,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Stop downloading',
                    iconSize: 18,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => downloads.cancel(
                      names.where((n) => !downloads.isDone(n)),
                    ),
                  ),
                ],
              ),
              Text(
                downloads.blockedReason ?? '$done of ${names.length}',
                style: Theme.of(context).textTheme.bodySmall!
                    .copyWith(fontFeatures: tabularFigures),
              ),
            ],
          );
        }
        if (done == names.length) {
          return IconButton(
            tooltip: 'Remove downloads',
            iconSize: 26,
            color: KodaColors.accent,
            icon: const Icon(Icons.download_done_rounded),
            onPressed: () => unawaited(_confirmRemove(context, names)),
          );
        }
        return IconButton(
          tooltip: 'Download all',
          iconSize: 26,
          icon: const Icon(Icons.download_rounded),
          onPressed: () => downloads.start(names),
        );
      },
    );
  }

  static Future<void> _confirmRemove(
    BuildContext context,
    List<String> names,
  ) async {
    final downloads = context.koda.downloads;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove downloads?'),
        content: Text(
          '${countSongs(names.length)} will be removed from this device. '
          'You can still stream them.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await downloads.remove(names);
  }
}

/// A plain cover for lists that have no name to draw one from.
class IconCover extends StatelessWidget {
  const IconCover(this.icon, {super.key, this.strong = false});
  final IconData icon;
  final bool strong;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: LayoutBuilder(
      builder: (context, box) => DecoratedBox(
        decoration: BoxDecoration(
          color: strong ? KodaColors.accent : KodaColors.raised,
          borderRadius: BorderRadius.circular(
            (box.maxWidth * 0.05).clamp(3, 10),
          ),
        ),
        child: Icon(
          icon,
          size: box.maxWidth * 0.46,
          color: strong ? KodaColors.onAccent : KodaColors.accent,
        ),
      ),
    ),
  );
}

enum _SongOrder {
  title('Title'),
  artist('Artist'),
  newest('Newest');

  const _SongOrder(this.label);
  final String label;
}

class AllSongsPage extends StatefulWidget {
  const AllSongsPage({super.key});

  @override
  State<AllSongsPage> createState() => _AllSongsPageState();
}

class _AllSongsPageState extends State<AllSongsPage> {
  _SongOrder _order = _SongOrder.title;

  @override
  Widget build(BuildContext context) {
    final library = context.koda.library;
    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final newest = library.newlyAdded;
        final songs = switch (_order) {
          _SongOrder.title => library.songs,
          // Songs arrive sorted by title, and artists keep that order.
          _SongOrder.artist => [
            for (final artist in library.artists)
              for (final song in artist.songs)
                if (library.artist(song.artists.first) == artist) song,
          ],
          _SongOrder.newest => newest,
        };
        return SongListPage(
          title: 'All songs',
          cover: const IconCover(Icons.music_note_rounded),
          songs: songs,
          emptyMessage: library.refreshing
              ? 'Loading songs…'
              : 'No songs yet. Check the folder address in Settings.',
          onRefresh: library.refresh,
          belowHeader: Padding(
            padding: EdgeInsets.fromLTRB(pageMargin(context), 0, 16, 8),
            child: Wrap(
              spacing: 8,
              children: [
                for (final order in _SongOrder.values)
                  if (order != _SongOrder.newest || newest.isNotEmpty)
                    ChoiceChip(
                      label: Text(order.label),
                      selected: _order == order,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _order = order),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class LikedPage extends StatelessWidget {
  const LikedPage({super.key});

  @override
  Widget build(BuildContext context) {
    final koda = context.koda;
    return ListenableBuilder(
      listenable: Listenable.merge([koda.collection, koda.library]),
      builder: (context, _) => SongListPage(
        title: 'Liked songs',
        cover: const IconCover(Icons.favorite_rounded, strong: true),
        songs: koda.library.resolve(koda.collection.likes),
        emptyMessage: 'Tap the heart on a song to keep it here.',
      ),
    );
  }
}

class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final koda = context.koda;
    final downloads = koda.downloads;
    return ListenableBuilder(
      listenable: Listenable.merge([downloads, koda.library]),
      builder: (context, _) {
        final unfinished = koda.library.resolve(downloads.unfinished);
        final failed = downloads.unfinished
            .where((n) => downloads.status(n) == DownloadStatus.failed)
            .toList();
        final text = Theme.of(context).textTheme;
        final margin = pageMargin(context);
        return SongListPage(
          title: 'Downloads',
          subtitle: downloads.songs.isEmpty
              ? null
              : '${countSongs(downloads.songs.length)}, '
                    '${formatBytes(downloads.totalBytes)}',
          cover: const IconCover(Icons.download_done_rounded),
          songs: koda.library.resolve(downloads.songs),
          emptyMessage: unfinished.isEmpty
              ? 'Download songs or whole playlists to play them offline.'
              : 'Songs appear here once they are saved.',
          belowHeader: unfinished.isEmpty
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(margin, 8, margin - 12, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              downloads.blockedReason ??
                                  (failed.length == unfinished.length
                                      ? "Couldn't download"
                                      : 'Downloading'),
                              style: text.titleLarge,
                            ),
                          ),
                          if (failed.isNotEmpty)
                            TextButton(
                              onPressed: () => downloads.start(failed),
                              child: const Text('Try again'),
                            ),
                          TextButton(
                            onPressed: () =>
                                downloads.cancel(downloads.unfinished),
                            child: const Text('Cancel all'),
                          ),
                        ],
                      ),
                    ),
                    for (final song in unfinished.take(20))
                      SongTile(
                        key: ValueKey('unfinished/${song.fileName}'),
                        song: song,
                        onPlay: () =>
                            unawaited(koda.player.playSongs([song], start: 0)),
                      ),
                    if (unfinished.length > 20)
                      Padding(
                        padding: EdgeInsets.all(margin),
                        child: Text(
                          'and ${unfinished.length - 20} more',
                          style: text.bodySmall,
                        ),
                      ),
                    if (downloads.songs.isNotEmpty)
                      Padding(
                        padding: EdgeInsets.fromLTRB(margin, 20, margin, 4),
                        child: Text('On this device', style: text.titleLarge),
                      ),
                  ],
                ),
        );
      },
    );
  }
}

class ArtistPage extends StatelessWidget {
  const ArtistPage(this.name, {super.key});
  final String name;

  @override
  Widget build(BuildContext context) {
    final library = context.koda.library;
    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final artist = library.artist(name);
        final own = artist?.songs.length ?? 0;
        final guest = artist?.featuredOn.length ?? 0;
        return SongListPage(
          title: artist?.name ?? name,
          subtitle: [
            if (own > 0) countSongs(own),
            if (guest > 0) 'featured on ${countSongs(guest)}',
          ].join(', '),
          cover: Cover(CoverDesign.artist(artist?.key ?? name), round: true),
          songs: artist?.allSongs ?? const [],
          emptyMessage: 'No songs by this artist are in the music folder.',
        );
      },
    );
  }
}

class PlaylistPage extends StatelessWidget {
  const PlaylistPage(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) {
    final koda = context.koda;
    final collection = koda.collection;
    return ListenableBuilder(
      listenable: Listenable.merge([collection, koda.library]),
      builder: (context, _) {
        final playlist = collection.playlist(id);
        if (playlist == null) {
          // Deleted while open; the page is on its way out.
          return const ColoredBox(color: KodaColors.background);
        }
        return SongListPage(
          title: playlist.name,
          cover: Cover(playlistCover(playlist)),
          songs: koda.library.resolve(playlist.songs),
          emptyMessage:
              'Nothing here yet. Choose “Add to playlist” in the menu of any '
              'song.',
          onReorder: (from, to) =>
              collection.moveInPlaylist(playlist, from, to),
          extrasFor: (song) => [
            SongAction(
              Icons.playlist_remove_rounded,
              'Remove from this playlist',
              () => _removeSong(context, playlist, song),
            ),
          ],
          actions: [
            PopupMenuButton<VoidCallback>(
              tooltip: 'Playlist options',
              icon: const Icon(Icons.more_horiz_rounded),
              onSelected: (run) => run(),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: () => unawaited(_rename(context, playlist)),
                  child: const Text('Rename'),
                ),
                PopupMenuItem(
                  value: () => _delete(context, playlist),
                  child: const Text('Delete playlist'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  static Future<void> _rename(BuildContext context, Playlist playlist) async {
    final collection = context.koda.collection;
    final name = await askPlaylistName(
      context,
      title: 'Rename playlist',
      action: 'Rename',
      initial: playlist.name,
    );
    if (name != null) collection.renamePlaylist(playlist, name);
  }

  static void _delete(BuildContext context, Playlist playlist) {
    final collection = context.koda.collection;
    final index = collection.playlists.indexOf(playlist);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    collection.deletePlaylist(playlist);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Deleted ${playlist.name}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => collection.restorePlaylist(playlist, index),
          ),
        ),
      );
  }

  static void _removeSong(BuildContext context, Playlist playlist, Song song) {
    final collection = context.koda.collection;
    final index = playlist.songs.indexOf(song.fileName);
    collection.removeFromPlaylist(playlist, song.fileName);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Removed ${song.title}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () =>
                collection.insertIntoPlaylist(playlist, index, song.fileName),
          ),
        ),
      );
  }
}
