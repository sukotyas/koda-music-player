import 'package:flutter_test/flutter_test.dart';

import '../tool/rename_feat.dart';

void main() {
  test('turns commas between featured artists into semicolons', () {
    expect(renamed('A_T_feat B, C, D.m4a'), 'A_T_feat B; C; D.m4a');
    expect(
      renamed('A_T_feat artist 2, artist 3.m4a'),
      'A_T_feat artist 2; artist 3.m4a',
    );
    expect(renamed('A_T_ft. B,C.M4A'), 'A_T_ft. B; C.M4A');
  });

  test('leaves commas elsewhere, and finished files, alone', () {
    expect(renamed('A, B_One, Two.m4a'), isNull);
    expect(renamed('A_T_feat B.m4a'), isNull);
    expect(renamed('A_T_feat B; C.m4a'), isNull);
    expect(renamed('A_T_feat B, C.mp3'), isNull);
  });

  test('protects artists whose name contains a comma', () {
    expect(renamed('A_T_feat Tyler, The Creator.m4a'), isNull);
    expect(
      renamed('A_T_feat B, tyler, the creator, C.m4a'),
      'A_T_feat B; tyler, the creator; C.m4a',
    );
    expect(
      renamed('A_T_feat Crosby, Stills, Nash & Young, B.m4a'),
      'A_T_feat Crosby, Stills, Nash & Young; B.m4a',
    );
    expect(
      renamed('A_T_feat 10,000 Maniacs, B.m4a'),
      'A_T_feat 10,000 Maniacs; B.m4a',
    );
    expect(
      renamed('A_T_feat Me, Myself, B.m4a', ['Me, Myself']),
      'A_T_feat Me, Myself; B.m4a',
    );
  });
}
