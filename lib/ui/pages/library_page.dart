import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/collection.dart';
import '../../koda.dart';
import '../cover.dart';
import '../layout.dart';
import '../shell_controller.dart';
import '../theme.dart';
import '../widgets/playlist_dialogs.dart';
import 'collection_pages.dart';
import 'search_page.dart';

/// The fixed lists, in the order the library tab and the sidebar show them.
const libraryLists = [
  (
    name: 'songs',
    title: 'All songs',
    icon: Icons.music_note_rounded,
    page: AllSongsPage(),
  ),
  (
    name: 'artists',
    title: 'Artists',
    icon: Icons.people_alt_rounded,
    page: ArtistsPage(),
  ),
  (
    name: 'liked',
    title: 'Liked songs',
    icon: Icons.favorite_rounded,
    page: LikedPage(),
  ),
  (
    name: 'downloads',
    title: 'Downloads',
    icon: Icons.download_done_rounded,
    page: DownloadsPage(),
  ),
];

Future<void> createPlaylistAndOpen(
  BuildContext context,
  void Function(Playlist playlist) open,
) async {
  final collection = context.koda.collection;
  final name = await askPlaylistName(
    context,
    title: 'New playlist',
    action: 'Create',
  );
  if (name != null) open(collection.createPlaylist(name));
}

/// The library tab on phones. The desktop layout has the sidebar instead, but
/// this page stays underneath as the start of the tab.
class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final koda = context.koda;
    final shell = context.shell;
    final text = Theme.of(context).textTheme;
    final margin = pageMargin(context);

    void openPlaylist(Playlist playlist) =>
        shell.open(PlaylistPage(playlist.id), name: 'playlist/${playlist.id}');

    return Material(
      color: KodaColors.background,
      child: ListenableBuilder(
        listenable: Listenable.merge([
          koda.collection,
          koda.library,
          koda.downloads,
        ]),
        builder: (context, _) {
          final counts = {
            'songs': countSongs(koda.library.songs.length),
            'artists': '${koda.library.artists.length} artists',
            'liked': countSongs(koda.collection.likes.length),
            'downloads': countSongs(koda.downloads.songs.length),
          };
          return ListView(
            padding: EdgeInsets.only(
              top: MediaQuery.paddingOf(context).top + 16,
              bottom: 32,
            ),
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(margin, 0, margin, 12),
                child: Text('Library', style: text.headlineLarge),
              ),
              for (final list in libraryLists)
                _Entry(
                  cover: IconCover(list.icon, strong: list.name == 'liked'),
                  title: list.title,
                  subtitle: counts[list.name]!,
                  onTap: () => shell.open(list.page, name: list.name),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(margin, 24, margin - 12, 4),
                child: Row(
                  children: [
                    Expanded(child: Text('Playlists', style: text.titleLarge)),
                    IconButton(
                      tooltip: 'New playlist',
                      icon: const Icon(Icons.add_rounded),
                      onPressed: () => unawaited(
                        createPlaylistAndOpen(context, openPlaylist),
                      ),
                    ),
                  ],
                ),
              ),
              if (koda.collection.playlists.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: margin),
                  child: Text(
                    'Playlists you make are kept on this device.',
                    style: text.bodySmall,
                  ),
                ),
              for (final playlist in koda.collection.playlists)
                _Entry(
                  cover: Cover(playlistCover(playlist)),
                  title: playlist.name,
                  subtitle: countSongs(playlist.songs.length),
                  onTap: () => openPlaylist(playlist),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.cover,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final Widget cover;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.symmetric(horizontal: pageMargin(context)),
    minVerticalPadding: 8,
    leading: SizedBox.square(dimension: 52, child: cover),
    title: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.titleMedium,
    ),
    subtitle: Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
    onTap: onTap,
  );
}
