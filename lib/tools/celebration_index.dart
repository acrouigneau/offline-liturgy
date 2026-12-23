import 'dart:convert';
import 'data_loader.dart';
import 'constants.dart';

final _indexFutures =
    Expando<Future<Map<String, String>>>("celebration indexes");

Future<Map<String, String>> _buildIndex(DataLoader dataLoader) async {
  final raw = await dataLoader.loadJson('calendar_data/index.json');
  final map = <String, String>{};
  if (raw.isEmpty) return map;
  final decoded = jsonDecode(raw) as Map<String, dynamic>;
  for (final e in decoded.entries) {
    final dir = (e.value as Map<String, dynamic>)['dir'] as String?;
    if (dir != null) map[e.key] = dir;
  }
  return map;
}

/// Returns the index (code → directory name) for this immutable asset source.
/// Concurrent reads share a future; an empty or failed load is not kept.
Future<Map<String, String>> celebrationDirIndex(DataLoader dataLoader) async {
  final key = assetCacheKey(dataLoader);
  final pending = _indexFutures[key] ??= _buildIndex(dataLoader);
  try {
    final index = await pending;
    if (index.isEmpty && identical(_indexFutures[key], pending)) {
      _indexFutures[key] = null;
    }
    return index;
  } catch (_) {
    if (identical(_indexFutures[key], pending)) _indexFutures[key] = null;
    rethrow;
  }
}

/// Returns the asset path of the YAML file of a celebration code, e.g.
/// 'calendar_data/sanctoral/roman/basil_the_great.yaml'.
Future<String> celebrationFilePath(String code, DataLoader dataLoader) async =>
    '${await dirPathForCode(code, dataLoader)}/$code.yaml';

/// Returns the asset path prefix for a celebration code, e.g. 'calendar_data/sanctoral'.
Future<String> dirPathForCode(String code, DataLoader dataLoader) async {
  final index = await celebrationDirIndex(dataLoader);
  return switch (index[code]) {
    'sanctoral' => sanctoralFilePath,
    _ => ferialFilePath,
  };
}
