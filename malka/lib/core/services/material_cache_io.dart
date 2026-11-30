import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'cached_material.dart';

Future<Directory> _cacheDirectory() async {
  final support = await getApplicationSupportDirectory();
  final directory = Directory(
    '${support.path}${Platform.pathSeparator}materials',
  );
  await directory.create(recursive: true);
  return directory;
}

Future<CachedMaterial?> readMaterial(int materialId) async {
  final directory = await _cacheDirectory();
  final stem = 'material_$materialId';
  final file = File('${directory.path}${Platform.pathSeparator}$stem.bin');
  final metadataFile = File(
    '${directory.path}${Platform.pathSeparator}$stem.json',
  );
  if (!await file.exists() || !await metadataFile.exists()) return null;
  final bytes = await file.readAsBytes();
  final metadata = jsonDecode(await metadataFile.readAsString());
  if (metadata is! Map) {
    throw const FormatException('Cached material metadata is invalid.');
  }
  return CachedMaterial(
    bytes: bytes,
    metadata: Map<String, dynamic>.from(metadata),
  );
}

Future<void> writeMaterial(
  int materialId,
  Uint8List bytes,
  Map<String, dynamic> metadata,
) async {
  final directory = await _cacheDirectory();
  final stem = 'material_$materialId';
  final file = File('${directory.path}${Platform.pathSeparator}$stem.bin');
  final metadataFile = File(
    '${directory.path}${Platform.pathSeparator}$stem.json',
  );
  await file.writeAsBytes(bytes, flush: true);
  await metadataFile.writeAsString(jsonEncode(metadata), flush: true);
}
