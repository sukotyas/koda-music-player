import 'package:flutter/widgets.dart';

/// Whether there is room for the desktop layout: sidebar, content, player bar.
/// A phone on its side is wide but too low for it.
bool isWide(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.width >= 760 && size.height >= 480;
}

/// Space between the content and the edges of the window.
double pageMargin(BuildContext context) => isWide(context) ? 28 : 16;

/// The height of a row that is [height] at normal text size, of which [text] is
/// taken up by text. The space around the text stays the same as it grows.
double rowHeight(BuildContext context, double height, {required double text}) =>
    height + MediaQuery.textScalerOf(context).scale(text) - text;

String formatDuration(Duration d) {
  final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
  if (d.inHours == 0) return '${d.inMinutes}:$seconds';
  return '${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, '0')}:$seconds';
}

String formatBytes(int bytes) {
  if (bytes < 1000 * 1000) return '${(bytes / 1000).ceil()} KB';
  if (bytes < 1000 * 1000 * 1000) {
    return '${(bytes / 1000 / 1000).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1000 / 1000 / 1000).toStringAsFixed(2)} GB';
}

String countSongs(int count) => count == 1 ? '1 song' : '$count songs';
