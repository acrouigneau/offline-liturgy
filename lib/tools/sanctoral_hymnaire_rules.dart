/// Optional supplement, separate from HymnaireOfficeRules' temporal rules.
/// Caller must pass the Common actually selected for the resolved office;
/// null means no common choice (not every available common).
abstract final class SanctoralHymnaireRules {
  static const _suffix = <String, String>{
    'advent': 'advent',
    'nativity': 'christmas',
    'christmasoctave': 'christmas',
    'christmas': 'christmas',
    'lent': 'lent',
    'holyweek': 'lent',
    'paschaloctave': 'paschal',
    'paschaltime': 'paschal',
  };
  static List<String> hierarchy(String code, String time) {
    code = code.trim().toLowerCase();
    final parts = code.split('_');
    final suffix = _suffix[time];
    return [
      for (var i = 1; i <= parts.length; i++) ...[
        parts.take(i).join('_'),
        if (suffix != null && !code.contains('_$suffix'))
          '${parts.take(i).join('_')}_$suffix',
      ],
    ];
  }

  static List<Map> _office(Map? map, String office, String? type) {
    if (map == null) return const [];
    List<Map> rows(String key) =>
        (map[key] as List? ?? const []).whereType<Map>().toList();
    return switch (office) {
      'readings' => [
          ...rows('Office des lectures'),
          ...rows('Office des lectures et secondes vêpres'),
        ],
      'morning' || 'lauds' => rows('Laudes'),
      'tierce' =>
        rows('Tierce').isNotEmpty ? rows('Tierce') : rows('Heure médiane'),
      'sexte' =>
        rows('Sexte').isNotEmpty ? rows('Sexte') : rows('Heure médiane'),
      'none' => rows('None').isNotEmpty ? rows('None') : rows('Heure médiane'),
      'compline' => rows('Complies'),
      'vespers1' => rows('Premières vêpres').isNotEmpty
          ? rows('Premières vêpres')
          : rows('Vêpres'),
      'vespers2' => [
          ...rows('Secondes vêpres'),
          ...rows('Office des lectures et secondes vêpres'),
        ].isNotEmpty
            ? [
                ...rows('Secondes vêpres'),
                ...rows('Office des lectures et secondes vêpres'),
              ]
            : rows('Vêpres'),
      'vespers' => type == 'vespers1'
          ? _office(map, 'vespers1', type)
          : _office(map, 'vespers2', type),
      _ => const [],
    };
  }

  static bool _applicable(
    Map row,
    String time,
    int? precedence,
    String? role,
    String? deceasedVariant,
  ) {
    if (row['deceasedVariant'] != null &&
        row['deceasedVariant'] != deceasedVariant) {
      return false;
    }
    final required = row['pastoralRole'];
    if (required != null && required != 'generic' && role != required) {
      return false;
    }
    List<String> seasonTimes(Object? season) => switch (season) {
          'Temps pascal' => const ['paschaltime', 'paschaloctave'],
          'Temps ordinaire' => const ['ot'],
          'Carême' => const ['lent', 'holyweek'],
          'Avent' => const ['advent'],
          'Noël' => const ['nativity', 'christmas', 'christmasoctave'],
          _ => const <String>[],
        };
    final season = row['season'];
    if (season != null && !seasonTimes(season).contains(time)) return false;
    final excluded = (row['seasonExclusions'] as List? ?? const []);
    if (excluded.any((s) => seasonTimes(s).contains(time))) return false;
    final rank = row['rank'] ?? row['degree'];
    if (rank != null) {
      if (precedence == null) return false;
      final expected = precedence <= 4
          ? 'Solennité'
          : precedence <= 8
              ? 'Fête'
              : 'Mémoire';
      final normalized = rank.toString().toLowerCase();
      final singular = expected.toLowerCase();
      if (normalized != singular && normalized != '${singular}s') return false;
    }
    return true;
  }

  static List<Map> _qualified(
    List<Map> rows,
    String time,
    int? precedence,
    String? role,
    String? deceasedVariant,
  ) {
    final xs = rows
        .where((r) => _applicable(r, time, precedence, role, deceasedVariant))
        .toList();
    return xs.any((r) => r['season'] != null)
        ? xs.where((r) => r['season'] != null).toList()
        : xs;
  }

  static List<String> select(
    Map<String, dynamic> selection, {
    String? celebrationCode,
    String? selectedCommon,
    List<String>? resolvedCommonList,
    String? deceasedVariant, // only from an explicit reader choice
    required String office,
    required String liturgicalTime,
    String? celebrationType,
    int? precedence,
  }) {
    if (selection['versionSchema'] != 1) return const [];
    const exactRole = {
      'pastors_pope': 'pape',
      'pastors_bishop': 'eveque',
      'pastors_multiple': 'multiple',
    };
    const roleCode = {
      'pape': 'pastors_pope',
      'eveque': 'pastors_bishop',
      'multiple': 'pastors_multiple',
    };
    final seen = (resolvedCommonList ?? const <String>[])
        .map((k) => exactRole[k])
        .whereType<String>()
        .toSet();
    final evidence =
        (selection['pastoralRoles'] as Map? ?? const {})[celebrationCode];
    final evidenceRole = evidence is Map ? evidence['role'] : null;
    final role = seen.length > 1
        ? null
        : seen.length == 1
            ? seen.single
            : const ['pape', 'eveque', 'pretre', 'multiple']
                    .contains(evidenceRole)
                ? evidenceRole as String
                : null;
    List<Map> rows(Map? m) => _qualified(
          _office(m, office, celebrationType),
          liturgicalTime,
          precedence,
          role,
          deceasedVariant,
        );
    List<String> ids(List<Map> r) =>
        r.map((e) => e['occurrenceId']).whereType<String>().toSet().toList();
    final proper = rows(
      (selection['propers'] as Map? ?? const {})[celebrationCode] as Map?,
    );
    if (proper.isNotEmpty) return ids(proper);
    // An explicit printed reference can only supply a missing Common when
    // the resolved office declares none. Never override an explicit opt-out.
    final references = selection['references'] as Map? ?? const {};
    final eligible = selectedCommon != null && selectedCommon.isNotEmpty
        ? [selectedCommon]
        : resolvedCommonList != null && resolvedCommonList.isEmpty
            ? (references[celebrationCode] as List? ?? const [])
                .whereType<String>()
                .toList()
            : const <String>[];
    if (eligible.isEmpty) return const [];
    final commons = selection['commons'] as Map? ?? const {};
    List<Map> selected = [];
    final all = <Map>[];
    for (final common in eligible) {
      final declaredRole = exactRole[common];
      if (declaredRole != null && declaredRole != role) continue;
      final chain = hierarchy(common, liturgicalTime);
      final extraRole = roleCode[role];
      if (common.startsWith('pastors') &&
          extraRole != null &&
          !chain.contains(extraRole)) {
        final after = chain.length > 1 &&
                _suffix.values.any((v) => chain[1] == 'pastors_$v')
            ? 2
            : 1;
        chain.insertAll(
          after,
          hierarchy(extraRole, liturgicalTime).where((k) => !chain.contains(k)),
        );
      }
      selected = [];
      for (final key in chain) {
        final next = rows(commons[key] as Map?);
        if (next.isNotEmpty) selected = next;
      }
      all.addAll(selected);
    }
    return ids(all);
  }
}
