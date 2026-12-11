import 'dart:convert';

import 'package:offline_liturgy/offline_liturgy.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('the generated calendar and the notices agree on Remi de Reims',
      () async {
    final loader = FileSystemDataLoader();
    final index = jsonDecode(await loader.loadJson('calendar_data/index.json'))
        as Map<String, dynamic>;
    for (final zone in ['france', 'lille']) {
      final key = '$zone/remigius_of_reims_bishop';
      final notice =
          loadYaml(await loader.loadYaml('calendar_data/sanctoral/$key.yaml'));
      expect(notice['celebration']['title'], 'Saint Remi');
      expect(index[key]['title'], 'Saint Remi');
    }
    expect(
        index['roman/francis_xavier_priest']['title'], 'Saint François Xavier');
  });
}
