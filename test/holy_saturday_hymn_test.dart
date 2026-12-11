import 'package:offline_liturgy/offline_liturgy.dart';
import 'package:test/test.dart';

void main() {
  test('the missing hymn is first at Holy Saturday Lauds', () async {
    final loader = FileSystemDataLoader();
    final data = await LiturgyData.load();
    for (final (date, code) in [
      (DateTime(2025, 4, 19), 'pour-inventer-d-autres-espaces'),
      (DateTime(2026, 4, 4), 'pour-inventer-d-autres-espaces'),
    ]) {
      final calendar = getCalendar(Calendar(), date, 'france', data);
      final choices = await morningDetection(calendar, date, loader);
      final office = await morningExport(
          choices.values.firstWhere((context) => context.isCelebrable));
      expect(office.hymn!.first.code, code);
      expect(office.hymn!.first.hymnData!.author, 'D. Rimaud / CNPL');
    }
  });
}
