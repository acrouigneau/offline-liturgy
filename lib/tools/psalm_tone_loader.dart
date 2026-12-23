import 'dart:convert';

import 'constants.dart';
import 'data_loader.dart';

final _psalmPart = RegExp(r'^(PSALM_\d+)_\d+$');
final _scoreName = RegExp(r'^[A-Za-z0-9_]+$');

/// Load the original logical score or resolve an exact-byte alias in an
/// optional compact distribution. Legacy assets do not need a manifest.
Future<String> loadPsalmTone(DataLoader loader, String code) async {
  final key = code.replaceFirstMapped(_psalmPart, (m) => m.group(1)!);
  if (!_scoreName.hasMatch(key)) return '';
  final original = await loader.load('$psalmTonesFilePath/$key.svg');
  if (original.isNotEmpty) return original;

  final manifest = await loader.loadJson('$psalmTonesFilePath/aliases.json');
  if (manifest.isEmpty) return '';
  try {
    final decoded = jsonDecode(manifest);
    if (decoded is! Map || decoded['version'] != 1) return '';
    final aliases = decoded['aliases'];
    final hashes = decoded['sha256'];
    if (aliases is! Map || hashes is! Map) return '';
    final target = aliases[key];
    // No recursive aliases, traversal or lookup of an absent canonical name.
    if (target is! String ||
        !_scoreName.hasMatch(target) ||
        target == key ||
        aliases[target] != target ||
        !hashes.containsKey(target)) {
      return '';
    }
    return loader.load('$psalmTonesFilePath/$target.svg');
  } on FormatException {
    return '';
  }
}
