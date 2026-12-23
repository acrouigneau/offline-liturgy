import 'dart:convert';

import 'constants.dart';
import 'data_loader.dart';

final _psalmPart = RegExp(r'^(PSALM_\d+)_\d+$');
final _scoreName = RegExp(r'^[A-Za-z0-9_]+$');

// Cache parsed aliases only for the lifetime of a particular data source.
// Simultaneous psalmody and invitatory loads share one pending parse.
final _aliasCache = Expando<Future<Map<String, String>?>>('psalm tone aliases');

Future<Map<String, String>?> _readAliases(DataLoader loader) async {
  final manifest = await loader.loadJson('$psalmTonesFilePath/aliases.json');
  if (manifest.isEmpty) return null;
  try {
    final decoded = jsonDecode(manifest);
    if (decoded is! Map || decoded['version'] != 1) return null;
    final aliases = decoded['aliases'];
    final hashes = decoded['sha256'];
    if (aliases is! Map || hashes is! Map) return null;
    final valid = <String, String>{};
    for (final entry in aliases.entries) {
      final key = entry.key;
      final target = entry.value;
      // No recursive aliases, traversal or lookup of an absent canonical name.
      if (key is String &&
          _scoreName.hasMatch(key) &&
          target is String &&
          _scoreName.hasMatch(target) &&
          aliases[target] == target &&
          hashes.containsKey(target)) {
        valid[key] = target;
      }
    }
    return valid;
  } on FormatException {
    return null;
  }
}

Future<Map<String, String>?> _aliases(DataLoader loader) async {
  final key = assetCacheKey(loader);
  final pending = _aliasCache[key] ??= _readAliases(loader);
  try {
    final result = await pending;
    if (result == null && identical(_aliasCache[key], pending)) {
      _aliasCache[key] = null; // absent or malformed: allow a later retry
    }
    return result;
  } catch (_) {
    if (identical(_aliasCache[key], pending)) {
      _aliasCache[key] = null;
    }
    rethrow;
  }
}

/// Load the original logical score or resolve an exact-byte alias in an
/// optional compact distribution. Legacy assets do not need a manifest.
Future<String> loadPsalmTone(DataLoader loader, String code) async {
  final key = code.replaceFirstMapped(_psalmPart, (m) => m.group(1)!);
  if (!_scoreName.hasMatch(key)) return '';
  final original = await loader.load('$psalmTonesFilePath/$key.svg');
  if (original.isNotEmpty) return original;

  final target = (await _aliases(loader))?[key];
  if (target == null || target == key) return '';
  return loader.load('$psalmTonesFilePath/$target.svg');
}
