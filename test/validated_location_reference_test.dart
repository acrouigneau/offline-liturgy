import 'dart:io';
import 'package:offline_liturgy/offline_liturgy.dart';
import 'package:offline_liturgy/tools/celebration_index.dart';
import 'package:test/test.dart';

/// Explicitly recorded missing local propers (December 2026).
/// They remain in their local calendars until authoritative texts are found;
/// nothing should invent a proper or drop a celebration to make this pass.
/// When a gap is repaired, remove it here in the same commit, so the
/// exception cannot silently mask a later regression.
const _knownMissing = {
  'switzerland/meinherad_of_einsiedeln_martyr_switzerland',
  'switzerland/beatus_of_lungern_hermit_switzerland',
  'switzerland/gall_of_switzerland_abbot',
  'belgium/bavo_of_ghent_hermit',
  'bordeaux/louis_beaulieu_priest_martyr',
  'nanterre/anniversary_of_the_dedication_of_the_cathedral',
};

void main() {
  test('validated calendars add no unresolved feast and index files exist',
      () async {
    final loader = FileSystemDataLoader();
    final data = await LiturgyData.loadFromDataLoader(loader);
    final missing = <String, String>{};
    final indexed = <String>{};
    final locations = data.validatedLocationIds.toList()..sort();
    expect(locations, isNotEmpty);

    // Three two-year windows cover ordinary and leap years, late/early
    // Advent and both years where a fixed day may occur twice or not at all.
    for (final year in [2025, 2030, 2048]) {
      for (final location in locations) {
        final calendar =
            getCalendar(Calendar(), DateTime(year, 3, 1), location, data);
        for (final entry in calendar.calendarData.entries) {
          for (final code in entry.value.feastList.values.expand((x) => x)) {
            if (data.knownCodes.contains(code)) {
              indexed.add(code);
            } else {
              missing.putIfAbsent(code, () => '$location ${entry.key}');
            }
          }
        }
      }
    }

    expect(missing.keys.toSet().difference(_knownMissing), isEmpty,
        reason:
            'Unexpected local codes: ${Map.fromEntries(missing.entries.where((e) => !_knownMissing.contains(e.key)))}');
    expect(_knownMissing.difference(missing.keys.toSet()), isEmpty,
        reason: 'Remove repaired or obsolete codes from _knownMissing');
    final absentFiles = <String>[];
    for (final code in indexed) {
      final path = await celebrationFilePath(code, loader);
      if (!File('assets/$path').existsSync()) absentFiles.add(code);
    }
    expect(absentFiles, isEmpty, reason: 'Indexed celebrations with no file');
  });
}
