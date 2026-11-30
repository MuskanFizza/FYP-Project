import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:malka/core/utils/api_exception.dart';
import 'package:malka/core/utils/error_mapper.dart';

void main() {
  group('ErrorMapper.toUserMessage', () {
    test('preserves clean validation details', () {
      expect(
        ErrorMapper.toUserMessage(
          const ApiException(statusCode: 400, detail: 'The OTP is invalid.'),
        ),
        'The OTP is invalid.',
      );
    });

    test('maps authentication and access failures to friendly messages', () {
      expect(
        ErrorMapper.toUserMessage(
          const ApiException(statusCode: 401, detail: 'Invalid token'),
        ),
        ErrorMapper.authenticationMessage,
      );
      expect(
        ErrorMapper.toUserMessage(
          const ApiException(statusCode: 403, detail: 'Forbidden'),
        ),
        ErrorMapper.accessMessage,
      );
    });

    test('maps connection and unsupported upload failures', () {
      expect(
        ErrorMapper.toUserMessage(http.ClientException('Connection reset')),
        ErrorMapper.connectionMessage,
      );
      expect(
        ErrorMapper.toUserMessage(
          const ApiException(statusCode: 415, detail: 'Unsupported format'),
        ),
        ErrorMapper.uploadMessage,
      );
      expect(
        ErrorMapper.toUserMessage(TimeoutException('request timed out')),
        ErrorMapper.connectionMessage,
      );
    });
  });
}
