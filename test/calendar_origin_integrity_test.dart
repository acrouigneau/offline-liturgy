import 'package:offline_liturgy/offline_liturgy.dart';
import 'package:test/test.dart';

DayContent _day(int year) => DayContent(
      liturgicalYear: year,
      liturgicalTime: 'ot',
      defaultCelebrationTitle: 'ot_1_1',
      precedence: 13,
      liturgicalColor: 'green',
      breviaryWeek: 1,
    );

void main() {
  final date = DateTime(2026, 8, 24);
  final tomorrow = date.shift(1);

  Calendar withOrigin() {
    final calendar = Calendar()
      ..addDayContent(date, _day(2026))
      ..addDayContent(tomorrow, _day(2026))
      ..addItemToDay(date, 12, 'france/saint')
      ..setFeastOrigin(date, 'france/saint', 'France', 'en France');
    return calendar;
  }

  test('replacement of a key removes its former origin, at either rank', () {
    for (final rank in [12, 8]) {
      final calendar = withOrigin();
      calendar.addItemToDay(date, rank, 'diocese/saint');
      calendar.setFeastOrigin(date, 'diocese/saint', 'Diocèse', 'au diocèse');
      final day = calendar.getDayContent(date)!;
      expect(day.feastList[rank], ['diocese/saint']);
      expect(day.feastOrigins.keys, ['diocese/saint']);
      expect(day.feastOrigins['diocese/saint']?.name, 'Diocèse');
    }
  });

  test('reranking the same inherited key leaves its origin intact', () {
    final calendar = withOrigin();
    expect(
        calendar.addItemToDay(date, 8, 'diocese/saint',
            knownCodes: {'france/saint'}),
        'france/saint');
    final day = calendar.getDayContent(date)!;
    expect(day.feastList[8], ['france/saint']);
    expect(day.feastOrigins['france/saint']?.name, 'France');
  });

  test('moving transfers the origin, deleting clears it', () {
    final calendar = withOrigin();
    expect(calendar.moveItemToDate('saint', tomorrow, 8), 'france/saint');
    expect(calendar.getDayContent(date)!.feastOrigins, isEmpty);
    final target = calendar.getDayContent(tomorrow)!;
    expect(target.feastList[8], ['france/saint']);
    expect(target.feastOrigins['france/saint']?.name, 'France');
    expect(calendar.deleteItem('saint'), 'france/saint');
    expect(target.feastList, isEmpty);
    expect(target.feastOrigins, isEmpty);
  });

  test('moving outside the calendar cannot silently erase the feast', () {
    final calendar = withOrigin();
    expect(calendar.moveItemToDate('saint', tomorrow.shift(1), 8), isNull);
    final day = calendar.getDayContent(date)!;
    expect(day.feastList[12], ['france/saint']);
    expect(day.feastOrigins['france/saint']?.name, 'France');
  });

  test(
      'validated locations have no dangling origin for two full liturgical years',
      () async {
    final data = await LiturgyData.load();
    final unexpected = <String>{};
    for (final location in data.validatedLocationIds) {
      final calendar =
          getCalendar(Calendar(), DateTime(2025, 3, 1), location, data);
      for (final entry in calendar.calendarData.entries) {
        final keys = entry.value.feastList.values.expand((x) => x).toSet();
        for (final key in entry.value.feastOrigins.keys) {
          if (!keys.contains(key)) {
            unexpected.add('$location ${entry.key} $key');
          }
        }
      }
    }
    expect(unexpected, isEmpty);
  });
}
