import 'dart:io';

// --- DATA LOADER INTERFACE ---

/// Abstract interface to be implemented by the host project (Dart or Flutter)
abstract class DataLoader {
  Future<String> load(String relativePath);
  Future<String> loadJson(String relativePath) => load(relativePath);
  Future<String> loadYaml(String relativePath) => load(relativePath);

  /// Returns the filenames (basename only, e.g. "france.yaml") found under
  /// [prefix] in the asset tree. Default returns an empty list.
  Future<List<String>> listFiles(String prefix) async => const [];
}

/// Identity token for one immutable asset source. Do not share a token
/// between different bundles or versions of the same bundle.
class AssetCacheIdentity {}

/// Optional: loaders reading identical immutable assets can keep one stable
/// token, allowing the parsed-data caches to share a pending read or result
/// even if the host creates a new loader for each office. Existing loaders
/// need not implement this interface; they are isolated by instance.
abstract interface class SharedAssetDataLoader {
  AssetCacheIdentity get assetCacheIdentity;
}

/// The weak cache key for this loader's asset source.
Object assetCacheKey(DataLoader loader) => loader is SharedAssetDataLoader
    ? (loader as SharedAssetDataLoader).assetCacheIdentity
    : loader;

/// Default implementation for CLI/Server tools
class FileSystemDataLoader extends DataLoader {
  final String assetsPrefix;
  final Map<String, Future<String>> _cache = {};
  FileSystemDataLoader({this.assetsPrefix = './assets/'});

  @override
  Future<List<String>> listFiles(String prefix) async {
    final dir = Directory('$assetsPrefix$prefix');
    if (!await dir.exists()) return const [];
    final names = <String>[];
    await for (final entity in dir.list()) {
      if (entity is File) names.add(entity.uri.pathSegments.last);
    }
    return names;
  }

  @override
  Future<String> load(String path) {
    final cached = _cache[path];
    if (cached != null) return cached;
    late final Future<String> pending;
    pending = _readFile(path).then((text) => text,
        onError: (Object error, StackTrace stack) {
      if (identical(_cache[path], pending)) _cache.remove(path);
      Error.throwWithStackTrace(error, stack);
    });
    return _cache[path] = pending;
  }

  Future<String> _readFile(String path) async {
    final file = File('$assetsPrefix$path');
    return (await file.exists()) ? await file.readAsString() : '';
  }
}
