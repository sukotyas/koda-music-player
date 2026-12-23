import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Koda's mark: a K whose arms are arcs, like two grooves of a record.
class KodaMark extends StatelessWidget {
  const KodaMark({super.key, this.size = 28, this.color = KodaColors.accent});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: _MarkPainter(color)),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      paintKodaMark(canvas, Offset.zero & size, color);

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}

/// Also used by tool/make_icons.dart to draw the app icons.
void paintKodaMark(Canvas canvas, Rect box, Color color) {
  final side = box.shortestSide;
  final width = side * 0.17;
  final reach = side / 2 - width / 2;
  // The arms are narrower than the box is wide, so center what is drawn.
  final stem = box.center.dx - reach / 2 + width * 0.26;
  final middle = box.center.dy;
  final paint = Paint()
    ..color = color
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = width;

  // Each arm is a quarter circle around one end of the stem. A small gap keeps
  // the two apart where they meet.
  final radius = reach - width * 0.62;
  canvas
    ..drawLine(
      Offset(stem - width * 0.62, middle - reach),
      Offset(stem - width * 0.62, middle + reach),
      paint,
    )
    ..drawArc(
      Rect.fromCircle(
        center: Offset(stem + width * 0.72, middle - reach),
        radius: radius,
      ),
      0,
      pi / 2,
      false,
      paint,
    )
    ..drawArc(
      Rect.fromCircle(
        center: Offset(stem + width * 0.72, middle + reach),
        radius: radius,
      ),
      -pi / 2,
      pi / 2,
      false,
      paint,
    );
}

class KodaWordmark extends StatelessWidget {
  const KodaWordmark({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      KodaMark(size: size),
      SizedBox(width: size * 0.32),
      Text(
        'Koda',
        style: TextStyle(
          fontSize: size * 0.8,
          height: 1,
          fontWeight: FontWeight.w800,
          letterSpacing: -size * 0.02,
          color: KodaColors.text,
        ),
      ),
    ],
  );
}
