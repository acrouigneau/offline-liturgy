import 'package:offline_liturgy/offline_liturgy.dart';
import 'package:test/test.dart';

void main() {
  test('Saint Eugène de Mazenod resolves the existing Canadian proper',
      () async {
    final data = await LiturgyData.load();
    final loader = FileSystemDataLoader();
    final date = DateTime(2026, 5, 21);
    final calendar = getCalendar(Calendar(), date, 'canada', data);
    final day = calendar.getDayContent(date)!;
    const code = 'canada/eugene_de_mazenod_bishop';
    expect(day.feastList[12], contains(code));
    expect(day.feastList.values.expand((x) => x),
        isNot(contains('canada/eugene_de_mazenot_bishop')));
    final candidates = await morningDetection(calendar, date, loader);
    final candidate =
        candidates.values.singleWhere((c) => c.celebrationCode == code);
    expect(candidate.celebrationTitle, 'Saint Eugène de Mazenod');
    expect((await morningExport(candidate)).oration, isNotEmpty);
  });
}
