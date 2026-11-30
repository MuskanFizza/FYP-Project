import 'dart:typed_data';

import 'cached_material.dart';

final Map<int, CachedMaterial> _materials = <int, CachedMaterial>{};

Future<CachedMaterial?> readMaterial(int materialId) async {
  final cached = _materials[materialId];
  if (cached == null) return null;
  return CachedMaterial(
    bytes: Uint8List.fromList(cached.bytes),
    metadata: Map<String, dynamic>.from(cached.metadata),
  );
}

Future<void> writeMaterial(
  int materialId,
  Uint8List bytes,
  Map<String, dynamic> metadata,
) async {
  _materials[materialId] = CachedMaterial(
    bytes: Uint8List.fromList(bytes),
    metadata: Map<String, dynamic>.from(metadata),
  );
}
