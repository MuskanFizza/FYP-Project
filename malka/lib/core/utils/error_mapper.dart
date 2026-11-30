import 'dart:async';

import 'package:http/http.dart' as http;

import 'api_exception.dart';

class ErrorMapper {
  static const String connectionMessage =
      'Unable to connect to the server. Please check your Wi-Fi or server connection and try again.';
  static const String authenticationMessage =
      'Your session expired or your credentials are incorrect. Please sign in again.';
  static const String accessMessage =
      'You do not have permission to view this material yet.';
  static const String notFoundMessage =
      'No study materials or records found yet.';
  static const String serverMessage =
      'The AI study assistant or server is temporarily unavailable. Please try again in a moment.';
  static const String uploadMessage =
      "We couldn't upload this file. Please choose a valid PDF, image, audio, or Word/PowerPoint document.";

  static String toUserMessage(Object error) {
    if (error is ApiException) {
      switch (error.statusCode) {
        case 400:
          return _isUploadFailure(error.detail)
              ? uploadMessage
              : _cleanValidationDetail(error.detail);
        case 422:
          return 'Please check the information and try again.';
        case 401:
          return authenticationMessage;
        case 403:
          return accessMessage;
        case 404:
          return notFoundMessage;
        case 413:
        case 415:
          return uploadMessage;
        case 500:
        case 503:
          return serverMessage;
        default:
          return _safeDetail(error.detail);
      }
    }

    if (error is TimeoutException ||
        error is http.ClientException ||
        _containsAny(error.toString().toLowerCase(), <String>[
          'socketexception',
          'clientexception',
          'httpexception',
          'connection refused',
          'connection reset',
          'failed host lookup',
          'network is unreachable',
          'timed out',
          'timeout',
        ])) {
      return connectionMessage;
    }

    return _safeDetail(error.toString());
  }

  static String _cleanValidationDetail(String detail) {
    final cleaned = _stripExceptionPrefix(detail.trim());
    if (_containsAny(cleaned.toLowerCase(), <String>[
      'traceback',
      'sqlstate',
      'pyodbc',
      'exception:',
      'internal server error',
    ])) {
      return serverMessage;
    }
    return cleaned.isEmpty
        ? 'Please check the information and try again.'
        : cleaned;
  }

  static String _safeDetail(String raw) {
    final lowered = raw.toLowerCase();
    if (_containsAny(lowered, <String>[
      '401',
      'unauthorized',
      'invalid token',
      'expired token',
    ])) {
      return authenticationMessage;
    }
    if (_containsAny(lowered, <String>[
      'socketexception',
      'clientexception',
      'httpexception',
      'connection refused',
      'connection reset',
      'failed host lookup',
      'network is unreachable',
      'timed out',
      'timeout',
    ])) {
      return connectionMessage;
    }
    if (_containsAny(lowered, <String>['403', 'forbidden', 'access denied'])) {
      return accessMessage;
    }
    if (_containsAny(lowered, <String>['404', 'not found'])) {
      return notFoundMessage;
    }
    if (_containsAny(lowered, <String>[
      '500',
      '503',
      'traceback',
      'sqlstate',
      'pyodbc',
      'internal server error',
    ])) {
      return serverMessage;
    }
    if (_isUploadFailure(lowered)) return uploadMessage;
    final cleaned = _stripExceptionPrefix(raw.trim());
    if (cleaned.isEmpty ||
        _containsAny(cleaned.toLowerCase(), <String>[
          'exception',
          'stack trace',
          'traceback',
        ])) {
      return 'Something went wrong. Please try again.';
    }
    return cleaned;
  }

  static bool _isUploadFailure(String message) {
    final lowered = message.toLowerCase();
    return _containsAny(lowered, <String>[
      'unsupported file',
      'file type is not supported',
      'selected file type',
      'invalid file format',
      'failed to upload',
      'upload failed',
    ]);
  }

  static String _stripExceptionPrefix(String value) {
    return value.replaceFirst(RegExp(r'^(Exception|StateError|Error):\s*'), '');
  }

  static bool _containsAny(String value, List<String> fragments) =>
      fragments.any(value.contains);
}
