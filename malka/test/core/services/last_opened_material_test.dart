import 'package:flutter_test/flutter_test.dart';
import 'package:malka/core/services/last_opened_material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('stores the latest material separately for each student', () async {
    await LastOpenedMaterial.write(12, <String, dynamic>{
      'material_id': 34,
      'title': 'Lecture notes',
      'download_url': '/materials/34/download',
    });
    await LastOpenedMaterial.write(13, <String, dynamic>{
      'material_id': 56,
      'title': 'Course reading',
    });

    expect(await LastOpenedMaterial.read(12), <String, dynamic>{
      'material_id': 34,
      'title': 'Lecture notes',
    });
    expect(await LastOpenedMaterial.read(13), <String, dynamic>{
      'material_id': 56,
      'title': 'Course reading',
    });
    expect(await LastOpenedMaterial.read(14), isNull);
  });

  test('rejects materials without a valid ID', () {
    expect(
      () => LastOpenedMaterial.write(12, <String, dynamic>{'title': 'Notes'}),
      throwsArgumentError,
    );
  });
}
