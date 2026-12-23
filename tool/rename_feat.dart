// Renames songs that separate featured artists with commas so they use
// semicolons, which is what Koda expects:
//
//   Artist_Title_feat One, Two, Three.m4a
//   Artist_Title_feat One; Two; Three.m4a
//
// Preview (changes nothing):
//   dart run tool/rename_feat.dart /path/to/music
//
// Rename for real:
//   dart run tool/rename_feat.dart /path/to/music --apply
//
// Keep a name that contains a comma in one piece (repeat as needed):
//   dart run tool/rename_feat.dart /path/to/music --keep "Tyler, The Creator"

// ignore_for_file: avoid_print

import 'dart:io';

/// Artists whose own name contains a comma. Add more with --keep.
const knownCommaNames = [
  'Tyler, The Creator',
  'Earth, Wind & Fire',
  'Crosby, Stills, Nash & Young',
  'Crosby, Stills & Nash',
  'Emerson, Lake & Palmer',
  'Blood, Sweat & Tears',
  'Peter, Paul and Mary',
  'Peter, Paul & Mary',
];

final _song = RegExp(r'\.m4a$', caseSensitive: false);
final _feat = RegExp(r'_\s*(?:featuring|feat|ft)\.?\s+', caseSensitive: false);

/// The new name for [fileName], or null when it can stay as it is.
String? renamed(String fileName, [List<String> keep = knownCommaNames]) {
  if (!_song.hasMatch(fileName)) return null;
  final markers = _feat.allMatches(fileName);
  if (markers.isEmpty) return null;

  final start = markers.last.end;
  final end = fileName.length - '.m4a'.length;
  var artists = fileName.substring(start, end);

  // Hide commas that belong to a name, longest names first.
  const hidden = '\u0000';
  for (final name in [...keep]..sort((a, b) => b.length - a.length)) {
    artists = artists.replaceAllMapped(
      RegExp(RegExp.escape(name), caseSensitive: false),
      (m) => m[0]!.replaceAll(',', hidden),
    );
  }
  // "10,000 Maniacs": a comma between digits is part of a number.
  artists = artists
      .replaceAll(RegExp(r'\s*(?<!\d),\s*|\s*,(?!\d)\s*'), '; ')
      .replaceAll(hidden, ',')
      .trim();

  final result =
      fileName.substring(0, start) + artists + fileName.substring(end);
  return result == fileName ? null : result;
}

void main(List<String> args) {
  final keep = [...knownCommaNames];
  final folders = <String>[];
  var apply = false;
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--apply') {
      apply = true;
    } else if (args[i] == '--keep' && i + 1 < args.length) {
      keep.add(args[++i]);
    } else if (args[i].startsWith('--')) {
      stderr.writeln('Unknown option: ${args[i]}');
      exit(64);
    } else {
      folders.add(args[i]);
    }
  }
  if (folders.length != 1 || !Directory(folders.single).existsSync()) {
    stderr.writeln(
      'Usage: dart run tool/rename_feat.dart <music folder> '
      '[--keep "Name, With Comma"] [--apply]',
    );
    exit(64);
  }

  final files = Directory(folders.single).listSync().whereType<File>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  final names = {for (final f in files) f.uri.pathSegments.last.toLowerCase()};

  var changes = 0;
  var skipped = 0;
  final unclear = <String>[];
  for (final file in files) {
    final name = file.uri.pathSegments.last;
    final artist = name.split('_').first;
    if (_song.hasMatch(name) && name.contains('_') && artist.contains(',')) {
      unclear.add(name);
    }
    final target = renamed(name, keep);
    if (target == null) continue;
    if (!names.add(target.toLowerCase())) {
      print('SKIPPED, that name is already taken:\n    $name\n    $target');
      skipped++;
      continue;
    }
    print('    $name\n -> $target');
    if (apply) {
      file.renameSync(
        file.parent.uri.resolve(Uri.encodeComponent(target)).toFilePath(),
      );
    }
    changes++;
  }

  print('');
  if (changes == 0 && skipped == 0) print('No featured artists need changing.');
  if (changes > 0) {
    print(
      apply
          ? 'Renamed $changes file(s).'
          : '$changes file(s) would be renamed. Check that no single artist '
                'was split in two (protect them with --keep), then run again '
                'with --apply.',
    );
  }
  if (skipped > 0) print('Skipped $skipped file(s).');
  if (unclear.isNotEmpty) {
    print(
      '\nThe main artist contains a comma in these files. They are left alone; '
      'use ";" yourself if they are really several artists:',
    );
    unclear.forEach(print);
  }
}
