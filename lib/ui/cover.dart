import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../library/song.dart';
import '../library/text.dart';

/// Cover art drawn from a name instead of loaded from a file.
///
/// The colors come from the artist, so one artist's songs belong together. The
/// drawing comes from the title. Every drawing is built from circles and bars,
/// like Koda's mark.
class CoverDesign {
  CoverDesign({required String colors, required String drawing})
    : _palette = _palettes[_hash(fold(colors)) % _palettes.length],
      _seed = _hash('$colors/$drawing');

  factory CoverDesign.song(Song song) =>
      CoverDesign(colors: song.artists.first, drawing: song.title);

  factory CoverDesign.artist(String name) =>
      CoverDesign(colors: name, drawing: name);

  final (Color, Color, Color) _palette;
  final int _seed;

  /// The background color, also used to tint the player.
  Color get ground => _palette.$1;

  static const _cream = Color(0xFFF4E6CC);
  static const _palettes = [
    (Color(0xFFF2B544), Color(0xFF12343A), Color(0xFFD9512C)),
    (Color(0xFFD9512C), _cream, Color(0xFF43140F)),
    (Color(0xFF2C6E73), _cream, Color(0xFFF2B544)),
    (_cream, Color(0xFF1C4147), Color(0xFFD9512C)),
    (Color(0xFF703A62), Color(0xFFF0BFAE), Color(0xFFF2B544)),
    (Color(0xFF26448C), _cream, Color(0xFFF08A84)),
    (Color(0xFFABC088), Color(0xFF23361F), _cream),
    (Color(0xFFF08A84), Color(0xFF571B35), _cream),
    (Color(0xFF14204A), Color(0xFF72C3E3), Color(0xFFF2B544)),
    (Color(0xFF87472C), Color(0xFFF0D59C), Color(0xFF231712)),
    (Color(0xFF58AD95), Color(0xFF10302F), _cream),
    (Color(0xFFC3B0E0), Color(0xFF382858), Color(0xFFD9512C)),
  ];

  /// FNV-1a. [String.hashCode] may differ between app versions; this doesn't,
  /// so a song keeps its cover.
  static int _hash(String text) {
    var hash = 0x811c9dc5;
    for (final unit in text.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash ^ (hash >> 15);
  }

  void paint(Canvas canvas, Size size) {
    final random = Random(_seed);
    final (ground, main, accent) = _palette;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(size.width, size.height);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 1, 1), _fill(ground));
    switch (random.nextInt(8)) {
      case 0:
        _grooves(canvas, random, main, accent);
      case 1:
        _rings(canvas, random, main, accent);
      case 2:
        _halves(canvas, random, main, accent);
      case 3:
        _bars(canvas, random, main, accent);
      case 4:
        _quarters(canvas, random, main, accent);
      case 5:
        _horizon(canvas, random, ground, main, accent);
      case 6:
        _dots(canvas, random, main, accent);
      default:
        _strings(canvas, random, main, accent);
    }
    canvas.restore();
  }

  static Paint _fill(Color color) => Paint()
    ..color = color
    ..isAntiAlias = true;

  static Paint _stroke(Color color, double width) => _fill(color)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width;

  static void _grooves(Canvas c, Random r, Color main, Color accent) {
    // Quarter circles that spread from two corners on the same side.
    final flipped = r.nextBool();
    final step = 0.1 + r.nextDouble() * 0.03;
    if (flipped) {
      c
        ..translate(1, 0)
        ..scale(-1, 1);
    }
    final split = 0.4 + r.nextDouble() * 0.2;
    for (final (corner, limit, color) in [
      (Offset.zero, split, main),
      (const Offset(0, 1), 1 - split, accent),
    ]) {
      for (var radius = step * 0.6; radius < limit; radius += step) {
        c.drawCircle(corner, radius, _stroke(color, step * 0.52));
      }
    }
    c.drawCircle(Offset(0.78, split), 0.1, _fill(main));
  }

  static void _rings(Canvas c, Random r, Color main, Color accent) {
    final center = Offset(r.nextInt(3) / 2, r.nextInt(3) / 2);
    final step = 0.13 + r.nextDouble() * 0.05;
    for (var i = 1; i < 10; i++) {
      c.drawCircle(center, i * step, _stroke(main, step * 0.42));
    }
    c.drawCircle(center, step * 1.2, _fill(accent));
  }

  static void _halves(Canvas c, Random r, Color main, Color accent) {
    final rows = 2 + r.nextInt(2);
    final height = 1 / rows;
    for (var i = 0; i < rows; i++) {
      final left = r.nextBool();
      final rect = Rect.fromCircle(
        center: Offset(
          left ? 0.5 - height / 4 : 0.5 + height / 4,
          (i + 0.5) * height,
        ),
        radius: height * 0.46,
      );
      c.drawArc(
        rect.shift(Offset((r.nextDouble() - 0.5) * 0.4, 0)),
        left ? pi / 2 : -pi / 2,
        pi,
        true,
        _fill(i.isEven ? main : accent),
      );
    }
  }

  static void _bars(Canvas c, Random r, Color main, Color accent) {
    final count = 5 + r.nextInt(4);
    final width = 1 / count;
    final highlighted = r.nextInt(count);
    for (var i = 0; i < count; i++) {
      final height = 0.2 + r.nextDouble() * 0.65;
      c.drawRect(
        Rect.fromLTWH(i * width, 1 - height, width * 0.72, height),
        _fill(i == highlighted ? accent : main),
      );
    }
    c.drawCircle(
      Offset((highlighted + 0.36) * width, 0.1),
      width * 0.36,
      _fill(accent),
    );
  }

  static void _quarters(Canvas c, Random r, Color main, Color accent) {
    final cells = 2 + r.nextInt(2);
    final side = 1 / cells;
    for (var x = 0; x < cells; x++) {
      for (var y = 0; y < cells; y++) {
        final corner = Offset(
          (x + r.nextInt(2)) * side,
          (y + r.nextInt(2)) * side,
        );
        c
          ..save()
          ..clipRect(Rect.fromLTWH(x * side, y * side, side, side))
          ..drawCircle(corner, side, _fill(r.nextInt(4) == 0 ? accent : main))
          ..restore();
      }
    }
  }

  static void _horizon(
    Canvas c,
    Random r,
    Color ground,
    Color main,
    Color accent,
  ) {
    final level = 0.5 + r.nextDouble() * 0.15;
    final radius = 0.26 + r.nextDouble() * 0.12;
    final x = 0.35 + r.nextDouble() * 0.3;
    c
      ..drawCircle(Offset(x, level), radius, _fill(accent))
      ..drawRect(Rect.fromLTRB(0, level, 1, 1), _fill(main));
    var gap = 0.05;
    for (var y = level + 0.05; y < 1; y += gap) {
      c.drawLine(Offset(0, y), Offset(1, y), _stroke(ground, 0.016));
      gap *= 1.25;
    }
  }

  static void _dots(Canvas c, Random r, Color main, Color accent) {
    final cells = 4 + r.nextInt(3);
    final side = 1 / cells;
    final focus = Offset(r.nextDouble(), r.nextDouble());
    final special = r.nextInt(cells * cells);
    for (var i = 0; i < cells * cells; i++) {
      final center = Offset(
        (i % cells + 0.5) * side,
        (i ~/ cells + 0.5) * side,
      );
      final distance = (center - focus).distance.clamp(0.0, 1.0);
      c.drawCircle(
        center,
        side * (0.46 - 0.34 * distance),
        _fill(i == special ? accent : main),
      );
    }
  }

  static void _strings(Canvas c, Random r, Color main, Color accent) {
    final count = 4 + r.nextInt(3);
    c
      ..translate(0.5, 0.5)
      ..rotate((r.nextDouble() - 0.5) * 1.4);
    for (var i = 0; i < count; i++) {
      final y = -0.42 + 0.84 * i / (count - 1);
      c.drawLine(Offset(-1, y), Offset(1, y), _stroke(main, 0.02 + 0.008 * i));
    }
    c.drawCircle(
      Offset(
        (r.nextDouble() - 0.5) * 0.4,
        -0.42 + 0.84 * r.nextInt(count) / (count - 1),
      ),
      0.15,
      _fill(accent),
    );
  }

  /// The cover as a PNG, for the lock screen and the media controls.
  Future<Uint8List> toPng(int side) async {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder), Size.square(side.toDouble()));
    final picture = recorder.endRecording();
    final image = await picture.toImage(side, side);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    image.dispose();
    return data!.buffer.asUint8List();
  }

  @override
  bool operator ==(Object other) =>
      other is CoverDesign &&
      other._seed == _seed &&
      other._palette == _palette;

  @override
  int get hashCode => Object.hash(_seed, _palette);
}

class Cover extends StatelessWidget {
  const Cover(this.design, {super.key, this.size, this.round = false});

  Cover.song(Song song, {super.key, this.size})
    : design = CoverDesign.song(song),
      round = false;

  final CoverDesign design;

  /// Side length. Null fills the available width.
  final double? size;
  final bool round;

  @override
  Widget build(BuildContext context) {
    final painted = RepaintBoundary(
      child: CustomPaint(painter: _CoverPainter(design), size: Size.infinite),
    );
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: AspectRatio(
          aspectRatio: 1,
          child: LayoutBuilder(
            builder: (context, box) => ClipRRect(
              borderRadius: BorderRadius.circular(
                round ? box.maxWidth / 2 : (box.maxWidth * 0.05).clamp(3, 10),
              ),
              child: painted,
            ),
          ),
        ),
      ),
    );
  }
}

class _CoverPainter extends CustomPainter {
  const _CoverPainter(this.design);
  final CoverDesign design;

  @override
  void paint(Canvas canvas, Size size) => design.paint(canvas, size);

  @override
  bool shouldRepaint(_CoverPainter old) => old.design != design;
}
