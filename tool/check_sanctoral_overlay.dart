import 'dart:convert';
import 'dart:io';
import 'package:offline_liturgy/tools/data_loader.dart';
import 'package:offline_liturgy/tools/hymnaire_catalog.dart';
import 'package:offline_liturgy/tools/sanctoral_hymnaire_rules.dart';

void main() async {
  final cat = await HymnaireCatalog.load(FileSystemDataLoader());
  final json =
      jsonDecode(File('assets/hymnaire/catalogue.json').readAsStringSync())
          as Map;
  final occurrences = json['occurrences'] as Map;
  var n = 0;
  for (final id in occurrences.keys
      .cast<String>()
      .where((s) => s.startsWith('hs-sanctoral-'))) {
    final occurrence = cat.occurrence(id)!;
    final hymn = cat.hymn(occurrence['hymneId'])!;
    final fr = cat.frenchTranslation(occurrence['hymneId'])!;
    final score = cat.chantScoreForOccurrence(id)!;
    assert(score['hymneChanteId'] == occurrence['hymneId']);
    assert((hymn['strophes'] as List).isNotEmpty);
    assert((fr['strophes'] as Map).isNotEmpty);
    assert(File('assets/hymnaire/${score['svg']}').existsSync());
    n++;
  }
  assert(n == 216);
  final map = jsonDecode(
          File('assets/hymnaire/sanctoral-selection.json').readAsStringSync())
      as Map<String, dynamic>;
  final proper = SanctoralHymnaireRules.select(map,
      celebrationCode: 'roman/dominic_de_guzman_priest',
      selectedCommon: 'martyr',
      office: 'morning',
      liturgicalTime: 'ot');
  assert(cat.chantScoreForOccurrence(proper.single) != null);
  assert(cat.chantScoreForOccurrence('nonexistent') == null);
  final temporal = cat.chantScoreForOccurrence('hs-p035-01')!;
  final alias = cat.chantScoreForOccurrence(
      'hs-sanctoral-alias-vexilla-regis-prodeunt-semaine-sainte-09-14-croix-glorieuse')!;
  assert(temporal['sha256'] == alias['sha256'] &&
      temporal['asset'] == alias['asset']);
  assert(cat.chantScoreForOccurrence('hs-p001-01')?['asset'] ==
      'hymnaire/scores/conditor-alme-siderum.svg');

  final actual = cat.sanctoralOccurrencesFor(
      celebrationCode: 'roman/dominic_de_guzman_priest',
      selectedCommon: 'martyr',
      office: 'lauds',
      liturgicalTime: 'ot');
  assert(actual.single.contains('novus-athleta'));
  final role = cat.sanctoralOccurrencesFor(
      celebrationCode: 'unknown',
      selectedCommon: 'pastors',
      resolvedCommonList: ['pastors_bishop'],
      office: 'readings',
      liturgicalTime: 'ot');
  assert(role.single.contains('eveque'));
  final absent = cat.sanctoralOccurrencesFor(
      celebrationCode: 'unknown',
      selectedCommon: null,
      office: 'lauds',
      liturgicalTime: 'ot');
  assert(absent.isEmpty);
  assert(cat.sanctoralOccurrencesFor(
      office: 'sexte',
      liturgicalTime: 'ot',
      selectedCommon: 'trespassed',
      resolvedCommonList: ['trespassed']).isEmpty);
  final chosen = cat.sanctoralOccurrencesFor(
      office: 'sexte',
      liturgicalTime: 'ot',
      selectedCommon: 'trespassed',
      resolvedCommonList: ['trespassed'],
      deceasedVariant: 'femaleSingle');
  assert(chosen.single.contains('defunte-sexte'));
  assert(cat.chantScoreForOccurrence(chosen.single) != null);
  print(
      '$n occurrences through exact HymnaireCatalog entry point; all source-backed discrete scores, translations and SVG paths resolved.');
}
