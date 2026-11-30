import 'package:flutter_test/flutter_test.dart';
import 'package:malka/core/data/user_session.dart';
import 'package:malka/core/services/api_service.dart';

void main() {
  tearDown(UserSession.instance.clear);

  test('login JWT is exposed as a bearer header', () {
    UserSession.instance.setUser({
      'access_token': 'signed.jwt.token',
      'token_type': 'bearer',
      'user': {'user_id': 42, 'role': 'student'},
    });

    expect(UserSession.instance.accessToken, 'signed.jwt.token');
    expect(ApiService.authHeaders['Authorization'], 'Bearer signed.jwt.token');

    UserSession.instance.clear();
    expect(ApiService.authHeaders.containsKey('Authorization'), isFalse);
  });
}
