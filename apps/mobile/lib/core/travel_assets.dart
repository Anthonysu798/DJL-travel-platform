import 'package:flutter/services.dart';

/// Asset paths within the travel UI stay independent of how it was mounted.
/// Flutter registers a dependency's bundled assets under packages/djl_travel/.
/// Leave global manifests and the translation package's own prefix intact.
final class TravelAssets extends CachingAssetBundle {
  TravelAssets(this.bundle);
  final AssetBundle bundle;
  static const package = 'djl_travel';
  static String _key(String key) =>
      key.startsWith('assets/') ? 'packages/$package/$key' : key;

  @override
  Future<ByteData> load(String key) => bundle.load(_key(key));

  @override
  Future<ImmutableBuffer> loadBuffer(String key) =>
      bundle.loadBuffer(_key(key));
}
