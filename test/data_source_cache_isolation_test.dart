import 'dart:async';
import 'dart:io';

import 'package:offline_liturgy/offline_liturgy.dart';
import 'package:offline_liturgy/assets/libraries/text_library.dart';
import 'package:offline_liturgy/tools/celebration_index.dart';
import 'package:offline_liturgy/tools/hymns_management.dart';
import 'package:offline_liturgy/tools/yaml_map_loader.dart';
import 'package:test/test.dart';

class _MemoryLoader extends DataLoader {
  final Map<String, String> files;
  final reads = <String, int>{};
  _MemoryLoader(this.files);

  @override
  Future<String> load(String relativePath) async {
    reads.update(relativePath, (n) => n + 1, ifAbsent: () => 1);
    return files[relativePath] ?? '';
  }
}

class _ControlledLoader extends DataLoader {
  final Future<String> Function(String path) read;
  _ControlledLoader(this.read);

  @override
  Future<String> load(String relativePath) => read(relativePath);
}

class _SharedLoader extends _MemoryLoader implements SharedAssetDataLoader {
  final AssetCacheIdentity identity;
  _SharedLoader(super.files, this.identity);

  @override
  AssetCacheIdentity get assetCacheIdentity => identity;
}

String _lists(String name) => """
hymn_list:
  ot: [$name]
tierce_hymn_list:
  ordinary: [$name]
sexte_hymn_list:
  ordinary: [$name]
none_hymn_list:
  ordinary: [$name]
no_draw_hymn_list: []
after_ascension_hymn_list: []
""";

void main() {
  test('distinct sources cannot share an index', () async {
    final a = _MemoryLoader({
      'calendar_data/index.json': '{"roman/a":{"dir":"sanctoral"}}',
    });
    final b = _MemoryLoader({
      'calendar_data/index.json': '{"roman/b":{"dir":"sanctoral"}}',
    });
    expect(await celebrationDirIndex(a), {'roman/a': 'sanctoral'});
    expect(await celebrationDirIndex(b), {'roman/b': 'sanctoral'});
    expect(await celebrationDirIndex(a), {'roman/a': 'sanctoral'});
  });

  test('distinct sources cannot share parsed YAML or cached misses', () async {
    final a = _MemoryLoader({'common.yaml': 'title: Alpha'});
    final b =
        _MemoryLoader({'common.yaml': 'title: Beta', 'only-b.yaml': 'yes: ok'});
    expect((await loadYamlMap('common.yaml', a))?['title'], 'Alpha');
    expect((await loadYamlMap('common.yaml', b))?['title'], 'Beta');
    expect(await loadYamlMap('only-b.yaml', a), isNull);
    expect((await loadYamlMap('only-b.yaml', b))?.values.single, 'ok');
  });

  test('distinct sources cannot share a text or a cached miss', () async {
    final library = TextLibrary<String>('texts', (x) => x, keepMisses: true);
    final a = _MemoryLoader({'texts/same.yaml': 'Alpha'});
    final b = _MemoryLoader(
        {'texts/same.yaml': 'Beta', 'texts/only-b.yaml': 'Only B'});
    expect(await library.get('same', a), 'Alpha');
    expect(await library.get('same', b), 'Beta');
    expect(await library.get('only-b', a), isNull);
    expect(await library.get('only-b', b), 'Only B');
  });

  test('distinct sources cannot share a season hymn list', () async {
    final a = _MemoryLoader({'hymns/000_list.yaml': _lists('alpha')});
    final b = _MemoryLoader({'hymns/000_list.yaml': _lists('beta')});
    expect((await getHymnsForSeason('ot', a)).single.code, 'alpha');
    expect((await getHymnsForSeason('ot', b)).single.code, 'beta');
  });

  test('one calendar and date do not imply one asset source', () async {
    final date = DateTime(2026, 6, 1);
    final calendar = Calendar()
      ..addDayContent(
          date,
          DayContent(
            liturgicalYear: 2026,
            liturgicalTime: 'ot',
            defaultCelebrationTitle: 'ot_1_1',
            precedence: 13,
            liturgicalColor: 'green',
            breviaryWeek: 1,
          ));
    final a = _MemoryLoader({
      'calendar_data/ferial_days/ot_1_1.yaml': 'celebration:\n  title: Alpha'
    });
    final b = _MemoryLoader({
      'calendar_data/ferial_days/ot_1_1.yaml': 'celebration:\n  title: Beta'
    });
    expect(
        (await detectCelebrations(calendar, date, a)).single.celebrationTitle,
        'Alpha');
    expect(
        (await detectCelebrations(calendar, date, b)).single.celebrationTitle,
        'Beta');
  });

  test('the same immutable source can share a pending parse across loaders',
      () async {
    final key = AssetCacheIdentity();
    final a = _SharedLoader({'shared.yaml': 'value: shared'}, key);
    final b = _SharedLoader({'shared.yaml': 'value: shared'}, key);
    final pair = await Future.wait(
        [loadYamlMap('shared.yaml', a), loadYamlMap('shared.yaml', b)]);
    expect(identical(pair[0], pair[1]), isTrue);
    expect((a.reads['shared.yaml'] ?? 0) + (b.reads['shared.yaml'] ?? 0), 1);
  });
  test('an immutable bundle shares index, text and hymns across loaders',
      () async {
    final key = AssetCacheIdentity();
    final files = {
      'calendar_data/index.json': '{"roman/shared":{"dir":"sanctoral"}}',
      'texts/shared.yaml': 'shared text',
      'hymns/000_list.yaml': _lists('shared'),
    };
    final a = _SharedLoader(files, key), b = _SharedLoader(files, key);
    final library = TextLibrary<String>('texts', (x) => x);
    final indexes =
        await Future.wait([celebrationDirIndex(a), celebrationDirIndex(b)]);
    expect(identical(indexes.first, indexes.last), isTrue);
    expect(
        await Future.wait([library.get('shared', a), library.get('shared', b)]),
        ['shared text', 'shared text']);
    expect((await getHymnsForSeason('ot', a)).single.code, 'shared');
    expect((await getHymnsForSeason('ot', b)).single.code, 'shared');
    for (final path in files.keys) {
      expect((a.reads[path] ?? 0) + (b.reads[path] ?? 0), 1, reason: path);
    }
  });

  test('a cache token is separate from another token of the same type',
      () async {
    final a = _SharedLoader(
        {'token-test.yaml': 'title: Alpha'}, AssetCacheIdentity());
    final b =
        _SharedLoader({'token-test.yaml': 'title: Beta'}, AssetCacheIdentity());
    expect((await loadYamlMap('token-test.yaml', a))?['title'], 'Alpha');
    expect((await loadYamlMap('token-test.yaml', b))?['title'], 'Beta');
  });
  test('concurrent sources are isolated even when Alpha fails after Beta',
      () async {
    final first = Completer<String>();
    final second = Completer<String>();
    var alphaReads = 0;
    var betaReads = 0;
    final a = _ControlledLoader((_) async {
      alphaReads++;
      return alphaReads == 1 ? first.future : 'title: Alpha';
    });
    final b = _ControlledLoader((_) {
      betaReads++;
      return second.future;
    });
    final alpha = loadYamlMap('interleaved.yaml', a);
    final beta = loadYamlMap('interleaved.yaml', b);
    second.complete('title: Beta');
    expect((await beta)?['title'], 'Beta');
    first.completeError(StateError('temporary failure'));
    expect(await alpha, isNull);
    expect((await loadYamlMap('interleaved.yaml', a))?['title'], 'Alpha');
    expect((await loadYamlMap('interleaved.yaml', b))?['title'], 'Beta');
    expect(alphaReads, 2);
    expect(betaReads, 1);
  });

  test('an evicted pending YAML read cannot evict its successful retry',
      () async {
    final first = Completer<String>();
    var reads = 0;
    final loader = _ControlledLoader((path) async {
      if (path == 'evicted.yaml') {
        reads++;
        return reads == 1 ? first.future : 'title: fresh';
      }
      return 'key: value';
    });
    final stale = loadYamlMap('evicted.yaml', loader);
    for (var i = 0; i < 256; i++) {
      await loadYamlMap('fill-$i.yaml', loader);
    }
    final fresh = await loadYamlMap('evicted.yaml', loader);
    expect(fresh?['title'], 'fresh');
    first.completeError(StateError('stale failure'));
    expect(await stale, isNull);
    expect(identical(await loadYamlMap('evicted.yaml', loader), fresh), isTrue);
    expect(reads, 2);
  });

  test('TextLibrary keepMisses does not retain a transient read error',
      () async {
    var reads = 0;
    final loader = _ControlledLoader((_) async {
      if (++reads == 1) throw StateError('temporary error');
      return 'recovered';
    });
    final library = TextLibrary<String>('texts', (x) => x, keepMisses: true);
    expect(await library.get('retry', loader), isNull);
    expect(await library.get('retry', loader), 'recovered');
    expect(reads, 2);
  });

  test(
      'filesystem loader retries an actual rejected read rather than caching it',
      () async {
    final dir = await Directory.systemTemp.createTemp('assets-cache-test-');
    try {
      final file = File('${dir.path}/transient.yaml');
      await file.writeAsBytes([0xff, 0xff]);
      final loader = FileSystemDataLoader(assetsPrefix: '${dir.path}/');
      await expectLater(loader.load('transient.yaml'), throwsA(anything));
      await file.writeAsString('recovered');
      expect(await loader.load('transient.yaml'), 'recovered');
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
