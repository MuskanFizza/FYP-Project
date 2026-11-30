import 'dart:typed_data';

class CachedMaterial {
  final Uint8List bytes;
  final Map<String, dynamic> metadata;

  const CachedMaterial({required this.bytes, required this.metadata});
}
