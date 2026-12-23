import 'package:flutter_test/flutter_test.dart';
import 'package:koda/library/song.dart';
import 'package:koda/library/text.dart';

void main() {
  void expectSong(
    String fileName, {
    required String title,
    required List<String> artists,
    List<String> featured = const [],
  }) {
    final song = Song.fromFileName(fileName);
    expect(song.title, title, reason: fileName);
    expect(song.artists, artists, reason: fileName);
    expect(song.featured, featured, reason: fileName);
  }

  test('reads artist and title', () {
    expectSong('Artist_Title.m4a', title: 'Title', artists: ['Artist']);
    expectSong('Artist_Title.M4A', title: 'Title', artists: ['Artist']);
    expectSong(' Artist _ Title .m4a', title: 'Title', artists: ['Artist']);
  });

  test('reads featured artists separated by semicolons', () {
    expectSong(
      'Artist_Title_feat Another Artist.m4a',
      title: 'Title',
      artists: ['Artist'],
      featured: ['Another Artist'],
    );
    expectSong(
      'Kanye West_Song_feat Tyler, The Creator; Jay-Z.m4a',
      title: 'Song',
      artists: ['Kanye West'],
      featured: ['Tyler, The Creator', 'Jay-Z'],
    );
  });

  test('reads joint main artists', () {
    expectSong('A; B_Title.m4a', title: 'Title', artists: ['A', 'B']);
  });

  test('accepts other spellings of feat', () {
    for (final feat in ['feat.', 'ft', 'ft.', 'Feat', 'FEAT.', 'featuring']) {
      expectSong(
        'A_Title_$feat B.m4a',
        title: 'Title',
        artists: ['A'],
        featured: ['B'],
      );
    }
  });

  test('keeps further underscores in the title', () {
    expectSong('A_One_Two_Three.m4a', title: 'One_Two_Three', artists: ['A']);
    expectSong(
      'A_One_Two_feat B.m4a',
      title: 'One_Two',
      artists: ['A'],
      featured: ['B'],
    );
  });

  test("doesn't mistake words that start with feat or ft", () {
    expectSong('A_Song_Feather.m4a', title: 'Song_Feather', artists: ['A']);
    expectSong('A_Defeat Me.m4a', title: 'Defeat Me', artists: ['A']);
  });

  test('accepts " - " between artist and title', () {
    expectSong(
      'Paper Boats - The Long Way.m4a',
      title: 'The Long Way',
      artists: ['Paper Boats'],
    );
    expectSong(
      'A - T_feat B; C.m4a',
      title: 'T',
      artists: ['A'],
      featured: ['B', 'C'],
    );
    expectSong('A - One - Two.m4a', title: 'One - Two', artists: ['A']);
    expectSong('A_One - Two.m4a', title: 'One - Two', artists: ['A']);
    expectSong('Jay-Z_Song.m4a', title: 'Song', artists: ['Jay-Z']);
    expectSong(
      'Twenty-One.m4a',
      title: 'Twenty-One',
      artists: ['Unknown artist'],
    );
  });

  test('copes with names that break the format', () {
    expectSong('Demo.m4a', title: 'Demo', artists: ['Unknown artist']);
    expectSong('_Demo.m4a', title: 'Demo', artists: ['Unknown artist']);
    expectSong('A_.m4a', title: 'A_', artists: ['A']);
    expectSong('A_T_feat ;;.m4a', title: 'T', artists: ['A']);
  });

  test('lists an artist once', () {
    expectSong(
      'A_T_feat B; a; b.m4a',
      title: 'T',
      artists: ['A'],
      featured: ['B'],
    );
  });

  test('describes the artists in one line', () {
    expect(
      Song.fromFileName('A; B_T_feat C; D.m4a').artistLine,
      'A, B feat. C, D',
    );
    expect(Song.fromFileName('A_T.m4a').artistLine, 'A');
  });

  test('fold ignores case, accents and punctuation', () {
    expect(fold('Beyoncé'), 'beyonce');
    expect(fold('Beyonce\u0301'), 'beyonce');
    expect(fold('JAY-Z'), fold('Jay Z'));
    expect(fold("Don't  Stop!"), 'dont stop');
    expect(fold('!!!'), '!!!');
    expect(fold('夜明けの電車'), '夜明けの電車');
  });
}
