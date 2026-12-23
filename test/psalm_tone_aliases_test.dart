import 'dart:convert';
import 'dart:io';

import 'package:offline_liturgy/offline_liturgy.dart';
import 'package:offline_liturgy/tools/resolve_office_content.dart';
import 'package:offline_liturgy/offices/compose_office.dart';
import 'package:offline_liturgy/tools/psalm_tone_loader.dart';
import 'package:test/test.dart';

class _Loader extends DataLoader {
  final Map<String, String> files;
  final List<String> reads = [];
  _Loader(this.files);

  @override
  Future<String> load(String relativePath) async {
    reads.add(relativePath);
    return files[relativePath] ?? '';
  }
}

const root = 'svg/psalm-tones';

void main() {
  test('legacy lookup and split psalms do not require a manifest', () async {
    final loader = _Loader({'$root/PSALM_134.svg': '<svg/>'});
    expect(await loadPsalmTone(loader, 'PSALM_134_1'), '<svg/>');
    expect(loader.reads, ['$root/PSALM_134.svg']);
  });

  test('compact lookup resolves an exact canonical asset', () async {
    final loader = _Loader({
      '$root/aliases.json': jsonEncode({
        'version': 1,
        'aliases': {'PSALM_17': 'NT_7', 'NT_7': 'NT_7'},
        'sha256': {'NT_7': 'fixture'},
      }),
      '$root/NT_7.svg': '<svg><metadata id="midi">AA==</metadata></svg>',
    });
    expect(
      await loadPsalmTone(loader, 'PSALM_17'),
      loader.files['$root/NT_7.svg'],
    );
  });

  test('absent or malformed manifest gives the legacy empty result', () async {
    for (final manifest in ['', 'not json', '[]', '{"version": 2}']) {
      final loader = _Loader({'$root/aliases.json': manifest});
      expect(await loadPsalmTone(loader, 'PSALM_17'), '');
    }
  });

  test('untrusted keys and recursive or unsafe aliases are rejected', () async {
    final loader = _Loader({
      '$root/aliases.json': jsonEncode({
        'version': 1,
        'aliases': {
          'PSALM_17': '../secret',
          '../secret': '../secret',
          'PSALM_19': 'NT_7',
          'NT_7': 'NT_8',
        },
        'sha256': {'../secret': 'x', 'NT_7': 'y'},
      }),
    });
    expect(await loadPsalmTone(loader, '../secret'), '');
    expect(await loadPsalmTone(loader, 'PSALM_17'), '');
    expect(await loadPsalmTone(loader, 'PSALM_19'), '');
    expect(loader.reads, isNot(contains('$root/../secret.svg')));
    expect(loader.reads, isNot(contains('$root/NT_7.svg')));
  });

  test('a removed alias reaches the actual office psalmody', () async {
    final entry = PsalmEntry(psalm: 'PSALM_17');
    final loader = FileSystemDataLoader();
    await resolveOfficeContent(
      psalmody: [entry],
      dataLoader: loader,
      psalmTones: true,
    );
    expect(entry.svgData, hasLength(1));
    expect(entry.svgData!.single, await loadPsalmTone(loader, 'NT_7'));
    expect(entry.svgData!.single, contains('<metadata id="midi">'));
  });

  test('one parse per loader, shared across parallel alias lookups', () async {
    _Loader fixture(String value) => _Loader({
          '$root/aliases.json': jsonEncode({
            'version': 1,
            'aliases': {'PSALM_17': 'NT_7', 'PSALM_19': 'NT_7', 'NT_7': 'NT_7'},
            'sha256': {'NT_7': 'fixture'}
          }),
          '$root/NT_7.svg': value,
        });
    final first = fixture('first');
    final second = fixture('second');
    expect(
        await Future.wait([
          loadPsalmTone(first, 'PSALM_17'),
          loadPsalmTone(first, 'PSALM_19'),
        ]),
        ['first', 'first']);
    expect(await loadPsalmTone(second, 'PSALM_17'), 'second');
    expect(first.reads.where((p) => p.endsWith('aliases.json')).length, 1);
    expect(second.reads.where((p) => p.endsWith('aliases.json')).length, 1);
  });

  test('a malformed manifest is not cached', () async {
    final loader = _Loader({'$root/aliases.json': 'broken'});
    expect(await loadPsalmTone(loader, 'PSALM_17'), '');
    loader.files['$root/aliases.json'] = jsonEncode({
      'version': 1,
      'aliases': {'PSALM_17': 'NT_7', 'NT_7': 'NT_7'},
      'sha256': {'NT_7': 'fixture'}
    });
    loader.files['$root/NT_7.svg'] = 'recovered';
    expect(await loadPsalmTone(loader, 'PSALM_17'), 'recovered');
  });

  test('invitatory and psalm splits/OT/NT retain their score', () async {
    final loader = FileSystemDataLoader();
    final inv = Invitatory(psalms: ['PSALM_17', 'PSALM_95']);
    await resolveOfficeContent(
        invitatory: inv, dataLoader: loader, psalmTones: true);
    expect(inv.psalmsSvgData!.length, 2);
    expect(inv.psalmsSvgData![0]!.single, await loadPsalmTone(loader, 'NT_7'));
    expect(inv.psalmsSvgData![1]!.single, await loadPsalmTone(loader, 'OT_26'));
    for (final pair in [
      ('PSALM_134_1', 'PSALM_112'),
      ('OT_22', 'OT_10'),
      ('NT_7', 'NT_7')
    ]) {
      final target = await loadPsalmTone(loader, pair.$2);
      expect(target, isNotEmpty);
      expect(await loadPsalmTone(loader, pair.$1), target, reason: pair.$1);
    }
  });

  test('completeHourPrayer loads the actual evangelical canticle score',
      () async {
    final loader = FileSystemDataLoader();
    final morning = Morning();
    final context = CelebrationContext(
        celebrationCode: 'fixture',
        date: DateTime(2026, 12, 23),
        dataLoader: loader,
        psalmTones: true);
    await completeHourPrayer(morning, context, canticleSvgCode: 'NT_2');
    expect(
        morning.canticleSvgData!.single, await loadPsalmTone(loader, 'NT_2'));
    expect(morning.canticleSvgData!.single, contains('<metadata id="midi">'));
  });

  test('all logical names in an installed compact manifest resolve', () async {
    final file = File('assets/$root/aliases.json');
    if (!file.existsSync()) return; // still accepts the legacy distribution
    final manifest = jsonDecode(file.readAsStringSync()) as Map;
    final aliases = manifest['aliases'] as Map;
    final loader = FileSystemDataLoader();
    for (final entry in aliases.entries) {
      final expected =
          File('assets/$root/${entry.value}.svg').readAsStringSync();
      expect(
        await loadPsalmTone(loader, entry.key as String),
        expected,
        reason: entry.key as String,
      );
    }
  });
}
