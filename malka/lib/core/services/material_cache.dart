import 'dart:typed_data';

import 'cached_material.dart';
import 'material_cache_memory.dart'
    if (dart.library.io) 'material_cache_io.dart'
    as platform;

class MaterialCache {
  static Future<CachedMaterial?> read(int materialId) =>
      platform.readMaterial(materialId);

  static Future<void> write(
    int materialId,
    Uint8List bytes,
    Map<String, dynamic> metadata,
  ) => platform.writeMaterial(materialId, bytes, metadata);
}
