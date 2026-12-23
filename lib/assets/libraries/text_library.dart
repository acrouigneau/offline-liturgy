import 'dart:developer';

import '../../tools/data_loader.dart';

/// Texts referenced by code (psalms, hymns, prefaces...): one YAML file per
/// code under [folder], read with [parse].
///
/// Each text is loaded once per immutable asset source, the load in
/// progress included. The host can explicitly share a source token across
/// loaders; different sources never share texts or cached misses.
/// A code that gives no text is kept as such only with [keepMisses].
class TextLibrary<T extends Object> {
  final String folder;
  final T? Function(String content) parse;
  final bool keepMisses;
  final _caches = Expando<Map<String, Future<T?>>>("text library");

  TextLibrary(this.folder, this.parse, {this.keepMisses = false});

  /// The text of [code], or null if its file is missing or invalid (logged).
  Future<T?> get(String code, DataLoader dataLoader) {
    final cache = _caches[assetCacheKey(dataLoader)] ??= {};
    final cached = cache[code];
    if (cached != null) return cached;
    late final Future<T?> pending;
    pending = _load(code, dataLoader).then((text) {
      if (text == null && !keepMisses && identical(cache[code], pending)) {
        cache.remove(code);
      }
      return text;
    }, onError: (Object error, StackTrace stack) {
      // A transient failure is not an immutable missing asset, even when
      // legitimate misses are kept.
      if (identical(cache[code], pending)) cache.remove(code);
      log('Cannot read $folder/$code',
          name: 'TextLibrary', level: 1000, error: error, stackTrace: stack);
      return null;
    });
    return cache[code] = pending;
  }

  Future<T?> _load(String code, DataLoader dataLoader) async {
    final content = await dataLoader.loadYaml('$folder/$code.yaml');
    return content.isEmpty ? null : parse(content);
  }
}
