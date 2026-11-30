import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class LastOpenedMaterial {
  static String _keyForStudent(int studentId) =>
      'last_opened_material_$studentId';

  static Future<Map<String, dynamic>?> read(int studentId) async {
    final preferences = await SharedPreferences.getInstance();
    final savedMaterial = preferences.getString(_keyForStudent(studentId));
    if (savedMaterial == null) return null;

    final decoded = jsonDecode(savedMaterial);
    if (decoded is! Map) {
      throw const FormatException('Last opened material record is invalid.');
    }
    final material = Map<String, dynamic>.from(decoded);
    if (material['material_id'] is! num) {
      throw const FormatException('Last opened material ID is invalid.');
    }
    return material;
  }

  static Future<void> write(
    int studentId,
    Map<String, dynamic> material,
  ) async {
    final materialId = (material['material_id'] as num?)?.toInt();
    if (studentId <= 0 || materialId == null || materialId <= 0) {
      throw ArgumentError('Student and material IDs must be positive.');
    }

    final record = <String, dynamic>{
      'material_id': materialId,
      for (final key in [
        'title',
        'file_type',
        'total_pages',
        'upload_date',
        'course_code',
        'course_name',
        'file_name',
      ])
        if (material[key] != null) key: material[key],
    };
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(
      _keyForStudent(studentId),
      jsonEncode(record),
    );
    if (!saved) {
      throw Exception('Could not save last opened material.');
    }
  }
}
