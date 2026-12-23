import 'dart:developer';

import 'package:yaml/yaml.dart';
import 'data_loader.dart';

/// Number of parsed files kept: enough for a whole day (detection, then
/// every office reading the same ferial, proper and common files) without
/// keeping the whole asset tree in memory.
const _maxParsedFiles = 256;

/// Parsed files per immutable asset source, most recently used last.
/// Separate loaders are isolated unless they explicitly share a cache token.
final _parsed =
    Expando<Map<String, Future<Map<String, dynamic>?>>>("parsed YAML");

/// Loads the YAML file at [relativePath] as a map, or null if the file is
/// missing, empty, invalid or not a map (an invalid file is logged).
/// Each file is parsed once per asset source, including concurrent callers;
/// the returned maps and lists are unmodifiable.
Future<Map<String, dynamic>?> loadYamlMap(
    String relativePath, DataLoader dataLoader) {
  final key = assetCacheKey(dataLoader);
  final parsed = _parsed[key] ??= {};
  final cached = parsed.remove(relativePath);
  if (cached != null) return parsed[relativePath] = cached;

  late final Future<Map<String, dynamic>?> future;
  future = _parse(relativePath, dataLoader).then((value) => value,
      onError: (Object error, StackTrace stack) {
    // Don't remove a newer read if the original was evicted and retried.
    if (identical(parsed[relativePath], future)) parsed.remove(relativePath);
    log('Cannot parse $relativePath',
        name: 'YamlMapLoader', level: 1000, error: error, stackTrace: stack);
    return null;
  });
  parsed[relativePath] = future;
  if (parsed.length > _maxParsedFiles) parsed.remove(parsed.keys.first);
  return future;
}

Future<Map<String, dynamic>?> _parse(
    String relativePath, DataLoader dataLoader) async {
  final content = await dataLoader.loadYaml(relativePath);
  return content.isEmpty ? null : parseYamlMap(content);
}

/// Parses YAML [content] as an unmodifiable map with string keys, or null
/// when it is not a map. Throws a [YamlException] on invalid YAML. For
/// files cached elsewhere (e.g. psalms); [loadYamlMap] caches them itself.
Map<String, dynamic>? parseYamlMap(String content) {
  final data = _frozen(loadYaml(content));
  return data is Map<String, dynamic> ? data : null;
}

/// Converts YAML maps and lists into unmodifiable Dart ones, with string
/// keys, recursively.
dynamic _frozen(dynamic value) => switch (value) {
      YamlMap map => Map<String, dynamic>.unmodifiable({
          for (final e in map.entries) e.key.toString(): _frozen(e.value),
        }),
      YamlList list => List<dynamic>.unmodifiable(list.map(_frozen)),
      _ => value,
    };
