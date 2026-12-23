/// Folds text so that search and artist grouping ignore case, accents and
/// punctuation: `Beyoncé`, `beyonce` and `BEYONCE` all fold to `beyonce`,
/// and `Jay-Z` matches `jay z`.
///
/// Handles both precomposed accents (é) and the decomposed form (e + ◌́) that
/// files copied from a Mac sometimes carry.
String fold(String input) {
  final lower = input.toLowerCase();
  final out = StringBuffer();
  for (final rune in lower.runes) {
    if (rune >= 0x300 && rune <= 0x36f) continue; // combining accents
    final char = String.fromCharCode(rune);
    if (_dropped.contains(char)) continue;
    if (_spaced.contains(char)) {
      out.write(' ');
    } else {
      out.write(_accents[char] ?? char);
    }
  }
  final folded = out.toString().replaceAll(_whitespace, ' ').trim();
  // A name made only of punctuation ("!!!") must not fold to nothing.
  return folded.isEmpty ? lower.trim() : folded;
}

final _whitespace = RegExp(r'\s+');
const _dropped = {"'", '’', '‘', '`', '.', '!', '?', '"', '“', '”'};
const _spaced = {'-', '–', '—', '_', '&', ',', '/', '(', ')', '[', ']', '+'};

final Map<String, String> _accents = () {
  const groups = {
    'a': 'àáâãäåāăą',
    'ae': 'æ',
    'c': 'çćĉċč',
    'd': 'ďđð',
    'e': 'èéêëēĕėęě',
    'g': 'ĝğġģ',
    'h': 'ĥħ',
    'i': 'ìíîïĩīĭįı',
    'j': 'ĵ',
    'k': 'ķ',
    'l': 'ĺļľŀł',
    'n': 'ñńņň',
    'o': 'òóôõöøōŏő',
    'oe': 'œ',
    'r': 'ŕŗř',
    's': 'śŝşšș',
    'ss': 'ß',
    't': 'ţťŧț',
    'th': 'þ',
    'u': 'ùúûüũūŭůűų',
    'w': 'ŵ',
    'y': 'ýÿŷ',
    'z': 'źżž',
  };
  return {
    for (final MapEntry(:key, :value) in groups.entries)
      for (final char in value.split('')) char: key,
  };
}();
