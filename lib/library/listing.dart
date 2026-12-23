import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

/// One audio file found in a folder listing.
typedef ListedFile = ({String name, DateTime? modified});

/// Cleans up a folder address typed by a person: adds `https://` and the
/// trailing slash, and drops `index.html`, queries and fragments.
///
/// Throws a [FormatException] with a readable message when it can't be used.
Uri normalizeSourceUrl(String input) {
  var text = input.trim();
  if (text.isEmpty) throw const FormatException('Enter the folder address.');
  if (!text.contains('://')) text = 'https://$text';

  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty || uri.host.contains('%')) {
    throw const FormatException("That doesn't look like a web address.");
  }
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    throw const FormatException(
      'The address must start with https:// or http://',
    );
  }

  var path = uri.path;
  final last = path.split('/').last;
  if (RegExp(r'^index\.\w+$', caseSensitive: false).hasMatch(last)) {
    path = path.substring(0, path.length - last.length);
  }
  if (!path.endsWith('/')) path = '$path/';
  return Uri(
    scheme: uri.scheme,
    userInfo: uri.userInfo,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: path,
  );
}

/// The address of [fileName] inside the folder [base].
Uri songUri(Uri base, String fileName) =>
    base.resolve('./${Uri.encodeComponent(fileName)}');

/// Reads the `.m4a` files out of an Apache, nginx, Caddy, lighttpd or similar
/// "Index of" page.
///
/// Works from each link's target, never its text, because servers shorten long
/// names in the visible text.
List<ListedFile> parseListing(String body, Uri base) {
  final files = <String, DateTime?>{};
  for (final link in html.parse(body).querySelectorAll('a[href]')) {
    final name = _fileNameFromHref(link.attributes['href']!, base);
    if (name == null) continue;
    files[name] ??= _modifiedDate(link);
  }
  return [
    for (final MapEntry(:key, :value) in files.entries)
      (name: key, modified: value),
  ];
}

String? _fileNameFromHref(String href, Uri base) {
  final List<String> segments;
  try {
    segments = base.resolve(href.trim()).pathSegments;
  } on FormatException {
    return null;
  } on ArgumentError {
    return null; // Percent-escapes that aren't valid UTF-8.
  }
  final folder = base.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.length != folder.length + 1) return null;
  for (var i = 0; i < folder.length; i++) {
    if (segments[i] != folder[i]) return null;
  }
  final name = segments.last;
  // "._name.m4a" files are metadata that macOS leaves on other file systems.
  if (name.startsWith('.')) return null;
  return name.toLowerCase().endsWith('.m4a') ? name : null;
}

final _isoDate = RegExp(r'(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})');
final _wordDate = RegExp(r'(\d{1,2})-([A-Za-z]{3})-(\d{4}) (\d{2}):(\d{2})');
const _months = [
  'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
  'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
];

DateTime? _modifiedDate(Element link) {
  Element? row = link.parent;
  while (row != null && row.localName != 'tr') {
    row = row.parent;
  }

  final String text;
  if (row != null) {
    final stamp = row.querySelector('time[datetime]')?.attributes['datetime'];
    final parsed = stamp == null ? null : DateTime.tryParse(stamp);
    if (parsed != null) return parsed.toUtc();
    text = row.text.replaceFirst(link.text, '');
  } else {
    final siblings = link.parentNode!.nodes;
    final next = siblings.indexOf(link) + 1;
    text = next < siblings.length ? siblings[next].text ?? '' : '';
  }

  if (_isoDate.firstMatch(text) case final m?) {
    return DateTime.utc(
      int.parse(m[1]!),
      int.parse(m[2]!),
      int.parse(m[3]!), //
      int.parse(m[4]!),
      int.parse(m[5]!),
    );
  }
  if (_wordDate.firstMatch(text) case final m?) {
    final month = _months.indexOf(m[2]!.toLowerCase()) + 1;
    if (month == 0) return null;
    return DateTime.utc(
      int.parse(m[3]!),
      month,
      int.parse(m[1]!), //
      int.parse(m[4]!),
      int.parse(m[5]!),
    );
  }
  return null;
}
