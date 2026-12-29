// Draws the app icons for every platform from the Koda mark:
//
//   flutter test tool/make_icons.dart

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:koda/ui/logo.dart';
import 'package:koda/ui/theme.dart';

enum _Shape { square, rounded, foreground }

Future<Uint8List> _draw(int side, _Shape shape) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  final full = Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble());
  var plate = full;
  if (shape == _Shape.rounded) {
    // macOS icons leave a margin around a rounded plate.
    plate = full.deflate(side * 0.098);
    canvas.drawRRect(
      RRect.fromRectAndRadius(plate, Radius.circular(plate.width * 0.225)),
      Paint()..color = KodaColors.background,
    );
  } else if (shape == _Shape.square) {
    canvas.drawRect(full, Paint()..color = KodaColors.background);
  }
  // Android crops the foreground to its middle two thirds.
  final markSide = plate.width * (shape == _Shape.foreground ? 0.46 : 0.66);
  paintKodaMark(
    canvas,
    Rect.fromCenter(center: full.center, width: markSide, height: markSide),
    KodaColors.accent,
  );
  final image = await recorder.endRecording().toImage(side, side);
  final data = await image.toByteData(format: ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// Wraps PNGs in the .ico container that Windows expects.
Uint8List _ico(Map<int, Uint8List> images) {
  final header = ByteData(6 + 16 * images.length)
    ..setUint16(2, 1, Endian.little)
    ..setUint16(4, images.length, Endian.little);
  final body = BytesBuilder();
  for (final (i, MapEntry(key: side, value: png)) in images.entries.indexed) {
    final at = 6 + 16 * i;
    header
      ..setUint8(at, side % 256)
      ..setUint8(at + 1, side % 256)
      ..setUint16(at + 4, 1, Endian.little)
      ..setUint16(at + 6, 32, Endian.little)
      ..setUint32(at + 8, png.length, Endian.little)
      ..setUint32(at + 12, header.lengthInBytes + body.length, Endian.little);
    body.add(png);
  }
  return (BytesBuilder()
        ..add(header.buffer.asUint8List())
        ..add(body.takeBytes()))
      .takeBytes();
}

void main() {
  test('draws the icons', () async {
    Future<void> save(String path, int side, _Shape shape) async =>
        File(path).writeAsBytes(await _draw(side, shape));

    const ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
    for (final file in Directory(ios).listSync().whereType<File>()) {
      final match = RegExp(r'Icon-App-([\d.]+)x[\d.]+@(\d)x\.png$')
          .firstMatch(file.path);
      if (match == null) continue;
      final side = (double.parse(match[1]!) * int.parse(match[2]!)).round();
      await save(file.path, side, _Shape.square);
    }

    const mac = 'macos/Runner/Assets.xcassets/AppIcon.appiconset';
    for (final side in [16, 32, 64, 128, 256, 512, 1024]) {
      await save('$mac/app_icon_$side.png', side, _Shape.rounded);
    }

    for (final side in [16, 24, 32, 48, 64, 128, 256, 512]) {
      await save('linux/packaging/icons/$side.png', side, _Shape.rounded);
    }

    const android = 'android/app/src/main/res';
    const densities = {
      'mdpi': 1.0,
      'hdpi': 1.5,
      'xhdpi': 2.0,
      'xxhdpi': 3.0,
      'xxxhdpi': 4.0,
    };
    for (final MapEntry(key: name, value: scale) in densities.entries) {
      final folder = '$android/mipmap-$name';
      await save(
        '$folder/ic_launcher.png',
        (48 * scale).round(),
        _Shape.square,
      );
      await save(
        '$folder/ic_launcher_foreground.png',
        (108 * scale).round(),
        _Shape.foreground,
      );
    }

    await File('windows/runner/resources/app_icon.ico').writeAsBytes(
      _ico({
        for (final side in [16, 32, 48, 256])
          side: await _draw(side, _Shape.square),
      }),
    );
  });
}
