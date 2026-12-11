import 'package:offline_liturgy/offline_liturgy.dart';
import 'package:test/test.dart';

void main() {
  test('the missing hymn is first at the Holy Innocents Office of Readings',
      () async {
    final loader = FileSystemDataLoader();
    final data = await LiturgyData.load();
    for (final date in [DateTime(2024, 12, 28), DateTime(2026, 12, 28)]) {
      final calendar = getCalendar(Calendar(), date, 'france', data);
      final choices = await readingsDetection(calendar, date, loader);
      final office = await readingsExport(
          choices.values.firstWhere((context) => context.isCelebrable));
      expect(office.hymn!.first.code, 'pourquoi-ce-lourd-silence');
      expect(office.hymn!.first.hymnData!.author, 'CFC / CNPL');
      expect(office.hymn!.map((h) => h.code), contains('une-parole-a-suffi'));
    }
  });
}
