import 'package:offline_liturgy/offline_liturgy.dart';
import 'package:test/test.dart';

void main() {
  test('an unresolved explicit proper is not replaced by an unrelated file',
      () {
    final date = DateTime(2026, 6, 1);
    final calendar = Calendar()
      ..addDayContent(
          date,
          DayContent(
            liturgicalYear: 2026,
            liturgicalTime: 'ot',
            defaultCelebrationTitle: 'ot_9_1',
            precedence: 13,
            liturgicalColor: 'green',
            breviaryWeek: 1,
          ));
    final loc = Location(
      id: 'local',
      language: 'french',
      geography: LocationGeography.diocese,
      frenchName: 'Local',
      frenchLocative: 'ici',
      feasts: [
        LocationFeast(
            key: 'saint',
            month: 6,
            day: 1,
            precedence: 12,
            properFile: 'france/saint')
      ],
    );
    loc.applyToCalendar(calendar, {
      'ADVENT': DateTime(2025, 11, 30),
      'CHRIST_KING': DateTime(2026, 11, 22)
    }, knownCodes: {
      'local/saint',
      'france/other'
    });
    expect(calendar.getDayContent(date)!.feastList, isEmpty);
    expect(calendar.getDayContent(date)!.feastOrigins, isEmpty);
  });

  test('the local feasts use a single existing French proper, not copies',
      () async {
    final data = await LiturgyData.load();
    final loader = FileSystemDataLoader();
    const cases = [
      (
        'mende',
        'charles_de_foucauld_priest',
        12,
        1,
        'Saint Charles de Foucauld'
      ),
      (
        'nanterre',
        'charles_de_foucauld_priest',
        12,
        1,
        'Saint Charles de Foucauld'
      ),
      (
        'paris',
        'charles_de_foucauld_priest',
        12,
        1,
        'Saint Charles de Foucauld'
      ),
      (
        'nanterre',
        'daniel_brottier_priest',
        2,
        28,
        'Bienheureux Daniel Brottier'
      ),
      ('paris', 'daniel_brottier_priest', 2, 28, 'Bienheureux Daniel Brottier'),
    ];
    for (final (location, key, month, day, title) in cases) {
      final date = DateTime(2026, month, day);
      final calendar = getCalendar(Calendar(), date, location, data);
      final content = calendar.getDayContent(date)!;
      final code = 'france/$key';
      expect(content.feastList[12], contains(code), reason: location);
      expect(content.feastOrigins[code]?.name,
          data.locationData[location]!.frenchName);
      final candidates = await morningDetection(calendar, date, loader);
      final candidate =
          candidates.values.singleWhere((c) => c.celebrationCode == code);
      expect(candidate.celebrationTitle, title);
      expect(candidate.commonList, contains('pastors'));
      final office = await morningExport(candidate);
      expect(office.oration, isNotEmpty);
      final france = getCalendar(Calendar(), date, 'france', data);
      expect(france.getDayContent(date)!.feastList.values.expand((x) => x),
          isNot(contains(code)));
    }
  });
}
