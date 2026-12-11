import 'package:offline_liturgy/assets/libraries/french_liturgy_labels.dart';
import 'package:test/test.dart';

void main() {
  test('public captions retain standard French forms', () {
    expect(massTypeLabels['DAWN_MASS'], 'Messe de l’aurore');
    expect(liturgicalTimeLabels['paschaloctave'], 'Octave pascale');
    expect(liturgicalTimeLabelsDative['paschaloctave'], 'de l’Octave pascale');
  });
}
