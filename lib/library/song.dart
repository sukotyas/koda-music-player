import 'text.dart';

/// A song, described entirely by its filename:
///
///     artist_title.m4a
///     artist_title_feat another artist.m4a
///     artist 1; artist 2_title_feat artist 3; artist 4.m4a
///
/// Rules: the first `_` ends the artist, the last `_feat ` starts the featured
/// artists, and everything between is the title. Only `;` separates artists, so
/// names such as `Tyler, The Creator` stay whole.
///
/// `artist - title.m4a` works too, as long as there is no `_` before the title.
class Song {
  Song._({
    required this.fileName,
    required this.title,
    required this.artists,
    required this.featured,
    this.addedAt,
  });

  factory Song.fromFileName(String fileName, {DateTime? addedAt}) {
    final name = fileName.replaceFirst(_extension, '');

    var rest = name;
    var featuredText = '';
    final markers = _featMarker.allMatches(name);
    if (markers.isNotEmpty) {
      rest = name.substring(0, markers.last.start);
      featuredText = name.substring(markers.last.end);
    }

    var separator = '_';
    var at = rest.indexOf(separator);
    if (at < 0) {
      separator = ' - ';
      at = rest.indexOf(separator);
    }
    final title = at < 0
        ? rest.trim()
        : rest.substring(at + separator.length).trim();
    var artists = at < 0
        ? const <String>[]
        : _splitArtists(rest.substring(0, at));
    if (artists.isEmpty) artists = const [unknownArtist];

    final known = artists.map(fold).toSet();
    final featured = [
      for (final artist in _splitArtists(featuredText))
        if (known.add(fold(artist))) artist,
    ];

    return Song._(
      fileName: fileName,
      title: title.isEmpty ? name.trim() : title,
      artists: artists,
      featured: featured,
      addedAt: addedAt,
    );
  }

  static const unknownArtist = 'Unknown artist';

  static final _extension = RegExp(r'\.m4a$', caseSensitive: false);
  static final _featMarker = RegExp(
    r'_\s*(?:featuring|feat|ft)\.?\s+',
    caseSensitive: false,
  );

  static List<String> _splitArtists(String text) {
    final seen = <String>{};
    return [
      for (final part in text.split(';').map((p) => p.trim()))
        if (part.isNotEmpty && seen.add(fold(part))) part,
    ];
  }

  /// The exact name on the server. This is the song's identity everywhere:
  /// likes, playlists, history and downloads all refer to it.
  final String fileName;
  final String title;
  final List<String> artists;
  final List<String> featured;

  /// When the file appeared on the server, if known.
  final DateTime? addedAt;

  late final Iterable<String> allArtists = [...artists, ...featured];

  late final String artistLine = featured.isEmpty
      ? artists.join(', ')
      : '${artists.join(', ')} feat. ${featured.join(', ')}';

  late final String foldedTitle = fold(title);
  late final String foldedArtists = allArtists.map(fold).join(' ');

  @override
  bool operator ==(Object other) => other is Song && other.fileName == fileName;

  @override
  int get hashCode => fileName.hashCode;

  @override
  String toString() => 'Song($fileName)';
}
