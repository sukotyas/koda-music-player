import 'package:material_ui/material_ui.dart';

import '../../koda.dart';
import '../../player/play_queue.dart';
import '../layout.dart';
import '../theme.dart';
import 'song_menu.dart';

/// Shuffle, previous, play, next and repeat.
class TransportButtons extends StatelessWidget {
  const TransportButtons({super.key, this.large = false});

  /// Phone size, for thumbs.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final player = context.koda.player;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final ready = player.entry != null;
        final repeat = player.repeat;
        final skipSize = large ? 38.0 : 26.0;
        return Row(
          mainAxisAlignment: large
              ? MainAxisAlignment.spaceBetween
              : MainAxisAlignment.center,
          children: [
            _Toggle(
              icon: Icons.shuffle_rounded,
              label: player.shuffled ? 'Turn shuffle off' : 'Turn shuffle on',
              on: player.shuffled,
              onPressed: () => player.setShuffled(!player.shuffled),
            ),
            IconButton(
              tooltip: 'Previous',
              iconSize: skipSize,
              color: KodaColors.text,
              icon: const Icon(Icons.skip_previous_rounded),
              onPressed: ready ? player.previous : null,
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: large ? 0 : 8),
              child: PlayButton(
                size: large ? 68 : 40,
                playing: player.playing,
                busy: player.buffering,
                onPressed: ready ? player.toggle : null,
              ),
            ),
            IconButton(
              tooltip: 'Next',
              iconSize: skipSize,
              color: KodaColors.text,
              icon: const Icon(Icons.skip_next_rounded),
              onPressed: player.hasNext ? player.next : null,
            ),
            _Toggle(
              icon: repeat == QueueRepeat.one
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
              label: switch (repeat) {
                QueueRepeat.off => 'Repeat all',
                QueueRepeat.all => 'Repeat this song',
                QueueRepeat.one => 'Turn repeat off',
              },
              on: repeat != QueueRepeat.off,
              onPressed: () => player.setRepeat(
                QueueRepeat.values[(repeat.index + 1) %
                    QueueRepeat.values.length],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A button that stays on. The dot shows it without relying on color.
class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.icon,
    required this.label,
    required this.on,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.bottomCenter,
    children: [
      IconButton(
        tooltip: label,
        isSelected: on,
        color: on ? KodaColors.accent : null,
        icon: Icon(icon),
        onPressed: onPressed,
      ),
      if (on)
        const Positioned(
          bottom: 4,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: KodaColors.accent,
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(dimension: 4),
          ),
        ),
    ],
  );
}

/// Position in the song, with the times beside it ([compact]) or below it.
class SeekBar extends StatefulWidget {
  const SeekBar({super.key, this.compact = false});
  final bool compact;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  /// Where the thumb is while it is being dragged, from 0 to 1.
  double? _dragged;

  @override
  Widget build(BuildContext context) {
    final player = context.koda.player;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) => StreamBuilder(
        stream: player.positionStream,
        builder: (context, _) {
          final length = player.duration;
          final total = length?.inMilliseconds ?? 0;
          double part(Duration d) =>
              total == 0 ? 0 : (d.inMilliseconds / total).clamp(0, 1);
          final value = _dragged ?? part(player.position);
          final shown = _dragged == null || length == null
              ? player.position
              : length * _dragged!;

          final slider = Slider(
            value: value,
            secondaryTrackValue: part(player.bufferedPosition).clamp(value, 1),
            semanticFormatterCallback: (_) =>
                '${formatDuration(shown)} of ${formatDuration(length ?? Duration.zero)}',
            onChanged: total == 0 ? null : (v) => setState(() => _dragged = v),
            onChangeEnd: (v) async {
              await player.seek(length! * v);
              if (mounted) setState(() => _dragged = null);
            },
          );
          final style = Theme.of(context).textTheme.bodySmall!
              .copyWith(fontFeatures: tabularFigures);
          Text time(String text) => Text(
            text,
            style: style,
            softWrap: false,
            overflow: TextOverflow.visible,
          );
          final position = time(formatDuration(shown));
          final end = time(length == null ? '–:––' : formatDuration(length));

          if (widget.compact) {
            final timeWidth = MediaQuery.textScalerOf(context).scale(44);
            return Row(
              children: [
                SizedBox(
                  width: timeWidth,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: position,
                  ),
                ),
                Expanded(child: SizedBox(height: 28, child: slider)),
                SizedBox(width: timeWidth, child: end),
              ],
            );
          }
          return Column(
            children: [
              // Line the track up with the text around it.
              SliderTheme(
                data: SliderTheme.of(context)
                    .copyWith(overlayShape: SliderComponentShape.noOverlay),
                child: SizedBox(height: 32, child: slider),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [position, end],
              ),
            ],
          );
        },
      ),
    );
  }
}

class VolumeControl extends StatelessWidget {
  const VolumeControl({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.koda.player;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) => Row(
        children: [
          Icon(
            player.volume == 0
                ? Icons.volume_off_rounded
                : player.volume < 0.5
                ? Icons.volume_down_rounded
                : Icons.volume_up_rounded,
          ),
          Expanded(
            child: Slider(
              value: player.volume,
              onChanged: player.setVolume,
              semanticFormatterCallback: (v) => 'Volume ${(v * 100).round()}%',
            ),
          ),
        ],
      ),
    );
  }
}
