import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../downloads/downloads.dart';
import '../../koda.dart';
import '../../library/song.dart';
import '../cover.dart';
import '../layout.dart';
import '../theme.dart';
import 'song_menu.dart';

/// One song in a list.
class SongTile extends StatefulWidget {
  const SongTile({
    super.key,
    required this.song,
    required this.onPlay,
    this.menuExtras = const [],
    this.trailing,
  });

  static double heightIn(BuildContext context) =>
      rowHeight(context, 64, text: 42);

  final Song song;
  final VoidCallback onPlay;

  /// Actions that only make sense in this list, such as "Remove from playlist".
  final List<SongAction> menuExtras;
  final Widget? trailing;

  @override
  State<SongTile> createState() => _SongTileState();
}

class _SongTileState extends State<SongTile> {
  bool _hovered = false;

  Song get song => widget.song;

  void _openMenu([Offset? position]) => unawaited(
    showSongMenu(context, song, extras: widget.menuExtras, position: position),
  );

  @override
  Widget build(BuildContext context) {
    final koda = context.koda;
    return ListenableBuilder(
      listenable: Listenable.merge([
        koda.player.now,
        koda.collection,
        koda.downloads,
        koda.network,
        koda.library,
      ]),
      builder: (context, _) {
        final now = koda.player.now.value;
        final current = now.fileName == song.fileName;
        final downloaded = koda.downloads.isDone(song.fileName);
        final missing = koda.library.song(song.fileName) == null;
        final available = !missing && (downloaded || !koda.network.offline);
        final text = Theme.of(context).textTheme;
        final margin = pageMargin(context);

        return InkWell(
          onTap: available ? widget.onPlay : null,
          onLongPress: _openMenu,
          onSecondaryTapUp: (details) => _openMenu(details.globalPosition),
          onHover: (hovered) => setState(() => _hovered = hovered),
          child: SizedBox(
            height: SongTile.heightIn(context),
            child: Padding(
              padding: EdgeInsets.only(left: margin, right: margin - 12),
              child: Row(
                children: [
                  Opacity(
                    opacity: available ? 1 : 0.4,
                    child: _CoverButton(
                      song: song,
                      playing: current && now.playing,
                      current: current,
                      hovered: _hovered && available,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Opacity(
                      opacity: available ? 1 : 0.45,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleMedium!.copyWith(
                              color: current ? KodaColors.accent : null,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            missing
                                ? 'No longer in the music folder'
                                : song.artistLine,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DownloadMark(song.fileName),
                  if (koda.collection.isLiked(song.fileName) || _hovered)
                    LikeButton(song),
                  ?widget.trailing,
                  IconButton(
                    tooltip: 'More for ${song.title}',
                    icon: const Icon(Icons.more_vert_rounded),
                    onPressed: () {
                      final box = context.findRenderObject()! as RenderBox;
                      _openMenu(
                        box.localToGlobal(Offset(box.size.width - 24, 44)),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CoverButton extends StatelessWidget {
  const _CoverButton({
    required this.song,
    required this.playing,
    required this.current,
    required this.hovered,
  });

  final Song song;
  final bool playing;
  final bool current;
  final bool hovered;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 46,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Cover.song(song),
        if (current || hovered)
          DecoratedBox(
            decoration: BoxDecoration(
              color: KodaColors.background.withValues(alpha: 0.62),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Icon(
              playing ? Icons.graphic_eq_rounded : Icons.play_arrow_rounded,
              color: current ? KodaColors.accent : KodaColors.text,
            ),
          ),
      ],
    ),
  );
}

class LikeButton extends StatelessWidget {
  const LikeButton(this.song, {super.key, this.size});
  final Song song;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final collection = context.koda.collection;
    return ListenableBuilder(
      listenable: collection,
      builder: (context, _) {
        final liked = collection.isLiked(song.fileName);
        return IconButton(
          tooltip: liked ? 'Remove from Liked songs' : 'Add to Liked songs',
          isSelected: liked,
          iconSize: size,
          color: liked ? KodaColors.accent : null,
          icon: Icon(
            liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          ),
          onPressed: () => collection.toggleLike(song.fileName),
        );
      },
    );
  }
}

/// Shows that a song is saved on this device, or how far along that is.
class DownloadMark extends StatelessWidget {
  const DownloadMark(this.fileName, {super.key});
  final String fileName;

  @override
  Widget build(BuildContext context) {
    final downloads = context.koda.downloads;
    return switch (downloads.status(fileName)) {
      DownloadStatus.none => const SizedBox.shrink(),
      DownloadStatus.done => const Icon(
        Icons.download_done_rounded,
        size: 18,
        semanticLabel: 'Downloaded',
      ),
      DownloadStatus.waiting => const Icon(
        Icons.schedule_rounded,
        size: 18,
        semanticLabel: 'Waiting to download',
      ),
      DownloadStatus.failed => const Icon(
        Icons.error_outline_rounded,
        size: 18,
        color: KodaColors.error,
        semanticLabel: 'Download failed',
      ),
      DownloadStatus.running => ValueListenableBuilder(
        valueListenable: downloads.progress(fileName)!,
        builder: (context, value, _) => SizedBox.square(
          dimension: 16,
          child: CircularProgressIndicator(
            value: value,
            strokeWidth: 2.5,
            backgroundColor: KodaColors.line,
            semanticsLabel: 'Downloading',
          ),
        ),
      ),
    };
  }
}
