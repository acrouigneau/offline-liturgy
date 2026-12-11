import 'package:offline_liturgy/assets/libraries/french_liturgy_labels.dart';
import 'package:test/test.dart';

void main() {
  test('both office introductions distinguish versicle from response', () {
    for (final key in ['officeIntroduction', 'officeIntroductionLent']) {
      final text = liturgyLabels[key]!;
      expect(text.split('\n').take(2),
          ['V/ Dieu, viens à mon aide.', 'R/ Seigneur, à notre secours.']);
      expect(text, contains('qui est, qui était et qui vient'));
    }
  });
}
