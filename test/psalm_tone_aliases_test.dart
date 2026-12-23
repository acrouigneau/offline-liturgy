import 'dart:convert';
import 'dart:io';

import 'package:offline_liturgy/offline_liturgy.dart';
import 'package:offline_liturgy/tools/data_loader.dart';
import 'package:offline_liturgy/tools/resolve_office_content.dart';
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

  test('all logical names in an installed compact manifest resolve', () async {
    final file = File('assets/$root/aliases.json');
    if (!file.existsSync()) return; // still accepts the legacy distribution
    final manifest = jsonDecode(file.readAsStringSync()) as Map;
    final aliases = manifest['aliases'] as Map;
    final loader = FileSystemDataLoader();
    for (final entry in aliases.entries) {
      final expected = File('assets/$root/${entry.value}.svg')
          .readAsStringSync();
      expect(
        await loadPsalmTone(loader, entry.key as String),
        expected,
        reason: entry.key as String,
      );
    }
  });
}
