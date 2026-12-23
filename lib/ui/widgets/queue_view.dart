import 'package:material_ui/material_ui.dart';

import '../../koda.dart';
import '../../player/play_queue.dart';
import '../cover.dart';
import '../layout.dart';
import '../theme.dart';

/// The current song and what comes after it. Upcoming songs can be dragged
/// into another order, played right away or taken out.
class QueueView extends StatelessWidget {
  const QueueView({super.key, this.header});
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final player = context.koda.player;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final text = Theme.of(context).textTheme;
        final upcoming = player.upcoming;
        final entry = player.entry;
        return CustomScrollView(
          slivers: [
            if (header != null) SliverToBoxAdapter(child: header),
            if (entry != null) ...[
              _label(text, 'Now playing'),
              SliverToBoxAdapter(child: _QueueRow(entry, current: true)),
            ],
            _label(
              text,
              'Next up',
              trailing: upcoming.isEmpty
                  ? null
                  : TextButton(
                      onPressed: player.clearUpcoming,
                      child: const Text('Clear'),
                    ),
            ),
            if (upcoming.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Text(
                    'Nothing else is queued. Use “Add to queue” on any song.',
                    style: text.bodySmall,
                  ),
                ),
              ),
            SliverReorderableList(
              itemCount: upcoming.length,
              itemExtent: _QueueRow.heightIn(context),
              onReorderItem: player.moveUpcoming,
              itemBuilder: (context, i) => _QueueRow(
                upcoming[i],
                key: ValueKey(upcoming[i].id),
                position: i,
              ),
            ),
            const SliverToBoxAdapter(
              child: SafeArea(child: SizedBox(height: 8)),
            ),
          ],
        );
      },
    );
  }

  static Widget _label(TextTheme text, String label, {Widget? trailing}) =>
      SliverToBoxAdapter(
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.only(left: 16, right: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: text.titleMedium!.copyWith(color: KodaColors.muted),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      );
}

class _QueueRow extends StatelessWidget {
  const _QueueRow(
    this.entry, {
    super.key,
    this.current = false,
    this.position = 0,
  });

  static double heightIn(BuildContext context) =>
      rowHeight(context, 58, text: 40);

  final QueueEntry entry;
  final bool current;
  final int position;

  @override
  Widget build(BuildContext context) {
    final player = context.koda.player;
    final text = Theme.of(context).textTheme;
    final song = entry.song;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: current ? null : () => player.playEntry(entry),
        child: SizedBox(
          height: heightIn(context),
          child: Row(
            children: [
              const SizedBox(width: 16),
              Cover.song(song, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium!.copyWith(
                        fontSize: 14,
                        color: current ? KodaColors.accent : null,
                      ),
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
              if (!current) ...[
                IconButton(
                  tooltip: 'Remove ${song.title} from the queue',
                  iconSize: 20,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => player.removeFromQueue(entry),
                ),
                ReorderableDragStartListener(
                  index: position,
                  child: const MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(4, 14, 16, 14),
                      child: Icon(
                        Icons.drag_handle_rounded,
                        semanticLabel: 'Drag to reorder',
                      ),
                    ),
                  ),
                ),
              ] else
                const SizedBox(width: 16),
            ],
          ),
        ),
      ),
    );
  }
}
