import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../koda.dart';
import '../library/song.dart';
import 'cover.dart';
import 'pages/collection_pages.dart';
import 'shell_controller.dart';
import 'theme.dart';
import 'widgets/queue_view.dart';
import 'widgets/song_menu.dart';
import 'widgets/song_tile.dart';
import 'widgets/transport.dart';

/// Bottom bar of the desktop layout.
class PlayerBar extends StatelessWidget {
  const PlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.koda.player;
    final shell = context.shell;
    final text = Theme.of(context).textTheme;
    return Container(
      height: 88,
      decoration: const BoxDecoration(
        color: KodaColors.surface,
        border: Border(top: BorderSide(color: KodaColors.line)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: ListenableBuilder(
              listenable: player,
              builder: (context, _) {
                final song = player.song;
                if (song == null) {
                  return Text('Pick a song to start', style: text.bodySmall);
                }
                return Row(
                  children: [
                    Cover.song(song, size: 56),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          _ArtistLink(song),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    LikeButton(song),
                  ],
                );
              },
            ),
          ),
          const Expanded(
            flex: 4,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [TransportButtons(), SeekBar(compact: true)],
            ),
          ),
          Expanded(
            flex: 3,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ListenableBuilder(
                  listenable: shell,
                  builder: (context, _) => IconButton(
                    tooltip: shell.queueOpen ? 'Hide queue' : 'Show queue',
                    isSelected: shell.queueOpen,
                    color: shell.queueOpen ? KodaColors.accent : null,
                    icon: const Icon(Icons.queue_music_rounded),
                    onPressed: shell.toggleQueue,
                  ),
                ),
                const SizedBox(width: 4),
                const SizedBox(width: 140, child: VolumeControl()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ArtistLink extends StatelessWidget {
  const _ArtistLink(this.song);
  final Song song;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      onTap: () => context.shell.open(
        ArtistPage(song.artists.first),
        name: 'artist/${song.artists.first}',
      ),
      child: Text(
        song.artistLine,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ),
  );
}

/// Strip above the tabs on phones. Tap it for the full player.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.koda.player;
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final song = player.song;
        if (song == null) return const SizedBox.shrink();
        return Material(
          color: KodaColors.raised,
          child: InkWell(
            onTap: () => unawaited(showNowPlaying(context)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                StreamBuilder(
                  stream: player.positionStream,
                  builder: (context, _) {
                    final total = player.duration?.inMilliseconds ?? 0;
                    return LinearProgressIndicator(
                      value: total == 0
                          ? 0
                          : player.position.inMilliseconds / total,
                      minHeight: 2,
                      backgroundColor: KodaColors.line,
                      semanticsLabel: 'Position in the song',
                    );
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                  child: Row(
                    children: [
                      Cover.song(song, size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              song.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.titleMedium,
                            ),
                            Text(
                              song.artistLine,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (player.buffering)
                        const Padding(
                          padding: EdgeInsets.all(14),
                          child: SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          ),
                        )
                      else
                        IconButton(
                          tooltip: player.playing ? 'Pause' : 'Play',
                          iconSize: 30,
                          color: KodaColors.text,
                          icon: Icon(
                            player.playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                          ),
                          onPressed: player.toggle,
                        ),
                      IconButton(
                        tooltip: 'Next',
                        iconSize: 28,
                        color: KodaColors.text,
                        icon: const Icon(Icons.skip_next_rounded),
                        onPressed: player.hasNext ? player.next : null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The full-screen player on phones. Swipe down to close.
Future<void> showNowPlaying(BuildContext context) {
  // The sheet sits outside the shell, so hand these over.
  final shell = context.shell;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(),
    constraints: const BoxConstraints(),
    builder: (context) =>
        ShellScope(controller: shell, child: const _NowPlaying()),
  );
}

class _NowPlaying extends StatelessWidget {
  const _NowPlaying();

  @override
  Widget build(BuildContext context) {
    final player = context.koda.player;
    final screen = MediaQuery.sizeOf(context);
    final padding = MediaQuery.viewPaddingOf(context);
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final song = player.song;
        if (song == null) return const SizedBox.shrink();
        final design = CoverDesign.song(song);
        final onItsSide = screen.width > screen.height;
        final cover = Center(
          child: AspectRatio(aspectRatio: 1, child: Cover(design)),
        );

        return AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          height: screen.height,
          color: Color.lerp(KodaColors.background, design.ground, 0.16),
          padding: padding + const EdgeInsets.fromLTRB(24, 4, 24, 16),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Close player',
                    iconSize: 30,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Queue',
                    icon: const Icon(Icons.queue_music_rounded),
                    onPressed: () => unawaited(_showQueue(context)),
                  ),
                  IconButton(
                    tooltip: 'More for ${song.title}',
                    icon: const Icon(Icons.more_vert_rounded),
                    onPressed: () => unawaited(
                      showSongMenu(
                        context,
                        song,
                        beforeNavigating: () =>
                            Navigator.of(context, rootNavigator: true).pop(),
                      ),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: onItsSide
                    ? Row(
                        children: [
                          Expanded(flex: 2, child: cover),
                          const SizedBox(width: 32),
                          Expanded(
                            flex: 3,
                            child: Center(
                              child: SingleChildScrollView(
                                child: _Controls(song),
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: min(32, screen.height * 0.03),
                              ),
                              child: cover,
                            ),
                          ),
                          _Controls(song),
                          SizedBox(height: min(24, screen.height * 0.03)),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  static Future<void> _showQueue(BuildContext context) =>
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        showDragHandle: true,
        useSafeArea: true,
        builder: (context) => SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.8,
          child: const QueueView(),
        ),
      );
}

class _Controls extends StatelessWidget {
  const _Controls(this.song);
  final Song song;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    song.artistLine,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium!.copyWith(
                      fontSize: 16,
                      color: KodaColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            LikeButton(song, size: 28),
          ],
        ),
        const SizedBox(height: 16),
        const SeekBar(),
        const SizedBox(height: 8),
        const TransportButtons(large: true),
      ],
    );
  }
}
