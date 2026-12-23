import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../koda.dart';
import '../../library/library.dart';
import '../../library/song.dart';
import '../cover.dart';
import '../layout.dart';
import '../shell_controller.dart';
import '../theme.dart';
import '../widgets/song_menu.dart';
import 'collection_pages.dart';
import 'settings_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  static const _rowLimit = 20;

  @override
  Widget build(BuildContext context) {
    final koda = context.koda;
    final library = koda.library;
    return ListenableBuilder(
      listenable: Listenable.merge([library, koda.collection]),
      builder: (context, _) {
        final text = Theme.of(context).textTheme;
        final margin = pageMargin(context);

        List<Song> known(List<String> names) =>
            [for (final name in names) ?library.song(name)]
                .take(_rowLimit)
                .toList();
        final recent = known(koda.collection.recent);
        final most = known(koda.collection.mostPlayed);
        final newest = library.newlyAdded.take(_rowLimit).toList();

        return Material(
          color: KodaColors.background,
          child: RefreshIndicator(
            onRefresh: library.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(
                top: MediaQuery.paddingOf(context).top + 16,
                bottom: 32,
              ),
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(margin, 0, margin - 12, 12),
                  child: Row(
                    children: [
                      Expanded(child: Text('Home', style: text.headlineLarge)),
                      if (!isWide(context))
                        IconButton(
                          tooltip: 'Settings',
                          icon: const Icon(Icons.settings_outlined),
                          onPressed: () => context.shell.open(
                            const SettingsPage(),
                            name: 'settings',
                          ),
                        ),
                    ],
                  ),
                ),
                const LibraryErrorBanner(),
                if (library.songs.isEmpty)
                  Padding(
                    padding: EdgeInsets.all(margin),
                    child: library.refreshing
                        ? const Center(child: CircularProgressIndicator())
                        : Text(
                            'Songs from your music folder will show up here.',
                            style: text.bodySmall,
                          ),
                  )
                else ...[
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: margin),
                    child: const _QuickStart(),
                  ),
                  if (recent.isNotEmpty) _SongRow('Recently played', recent),
                  if (most.isNotEmpty) _SongRow('Most played', most),
                  if (newest.isNotEmpty) _SongRow('Newly added', newest),
                  if (recent.isEmpty && newest.isEmpty)
                    _ArtistRow(library.artists.take(_rowLimit).toList()),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Says why the song list couldn't be refreshed.
class LibraryErrorBanner extends StatelessWidget {
  const LibraryErrorBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final koda = context.koda;
    return ListenableBuilder(
      listenable: Listenable.merge([koda.library, koda.network]),
      builder: (context, _) {
        final library = koda.library;
        if (library.error == null) return const SizedBox.shrink();
        final margin = pageMargin(context);
        final message = koda.network.offline
            ? "You're offline. Downloaded songs still play."
            : library.error!;
        return Container(
          margin: EdgeInsets.fromLTRB(margin, 0, margin, 16),
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          decoration: BoxDecoration(
            color: KodaColors.surface,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(
                koda.network.offline
                    ? Icons.wifi_off_rounded
                    : Icons.error_outline_rounded,
                color: koda.network.offline
                    ? KodaColors.muted
                    : KodaColors.error,
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(message)),
              TextButton(
                onPressed: library.refresh,
                child: const Text('Try again'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _QuickStart extends StatelessWidget {
  const _QuickStart();

  @override
  Widget build(BuildContext context) {
    final koda = context.koda;
    return ListenableBuilder(
      listenable: Listenable.merge([koda.library, koda.collection]),
      builder: (context, _) {
        final songs = koda.library.songs;
        final likes = koda.library.resolve(koda.collection.likes);
        return Row(
          children: [
            Expanded(
              child: _QuickButton(
                cover: const IconCover(Icons.shuffle_rounded, strong: true),
                title: 'Shuffle all',
                subtitle: countSongs(songs.length),
                onTap: () =>
                    unawaited(koda.player.playSongs(songs, shuffle: true)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _QuickButton(
                cover: const IconCover(Icons.favorite_rounded),
                title: 'Liked songs',
                subtitle: countSongs(likes.length),
                onTap: () =>
                    context.shell.open(const LikedPage(), name: 'liked'),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _QuickButton extends StatelessWidget {
  const _QuickButton({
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
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      color: KodaColors.surface,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Row(
          children: [
            SizedBox.square(dimension: 60, child: cover),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleMedium,
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.title, this.count, this.itemBuilder);
  final String title;
  final int count;
  final Widget Function(BuildContext context, int i) itemBuilder;

  @override
  Widget build(BuildContext context) {
    final margin = pageMargin(context);
    final cardWidth = isWide(context) ? 164.0 : 136.0;
    // Room for the cover and two lines of text, whatever the text size.
    final scaled = MediaQuery.textScalerOf(context).scale(44);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(margin, 28, margin, 12),
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        SizedBox(
          height: cardWidth + 12 + scaled,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: margin),
            itemCount: count,
            separatorBuilder: (_, _) => const SizedBox(width: 16),
            itemBuilder: (context, i) =>
                SizedBox(width: cardWidth, child: itemBuilder(context, i)),
          ),
        ),
      ],
    );
  }
}

class _SongRow extends StatelessWidget {
  const _SongRow(this.title, this.songs);
  final String title;
  final List<Song> songs;

  @override
  Widget build(BuildContext context) => _Row(
    title,
    songs.length,
    (context, i) => _Card(
      cover: Cover.song(songs[i]),
      title: songs[i].title,
      subtitle: songs[i].artistLine,
      onTap: () => unawaited(context.koda.player.playSongs(songs, start: i)),
      onMenu: (position) =>
          unawaited(showSongMenu(context, songs[i], position: position)),
    ),
  );
}

class _ArtistRow extends StatelessWidget {
  const _ArtistRow(this.artists);
  final List<Artist> artists;

  @override
  Widget build(BuildContext context) => _Row(
    'Artists',
    artists.length,
    (context, i) => _Card(
      cover: Cover(CoverDesign.artist(artists[i].key), round: true),
      title: artists[i].name,
      subtitle: countSongs(artists[i].allSongs.length),
      onTap: () => context.shell.open(
        ArtistPage(artists[i].name),
        name: 'artist/${artists[i].name}',
      ),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({
    required this.cover,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.onMenu,
  });

  final Widget cover;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final void Function(Offset? position)? onMenu;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      onLongPress: onMenu == null ? null : () => onMenu!(null),
      onSecondaryTapUp: onMenu == null
          ? null
          : (details) => onMenu!(details.globalPosition),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cover,
          const SizedBox(height: 8),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.titleMedium,
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }
}
