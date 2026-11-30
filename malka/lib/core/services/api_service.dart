import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/user_session.dart';
import '../utils/api_exception.dart';

class ApiService {
  // Change to:
  // - 'http://10.0.2.2:8000' for Android Emulator
  // - 'http://127.0.0.1:8000' for Windows/Web/iOS or USB `adb reverse tcp:8000 tcp:8000`
  // - 'http://<YOUR_PC_IPv4>:8000' for physical phone over Wi-Fi

  static const String baseUrl = 'http://127.0.0.1:8000';

  //static const String baseUrl ='http://192.168.100.8:8000'; // Replace with your backend server URL
  static const Duration _requestTimeout = Duration(seconds: 12);
  static const Duration _generationTimeout = Duration(seconds: 150);

  static Future<T> _withTimeout<T>(Future<T> request, Duration timeout) async {
    try {
      return await request.timeout(timeout);
    } on TimeoutException {
      throw const ApiException(
        statusCode: 408,
        detail: 'The request timed out. Please try again.',
      );
    }
  }

  static Future<http.Response> _get(
    Uri uri, {
    Map<String, String>? headers,
    Duration timeout = _requestTimeout,
  }) => _withTimeout(http.get(uri, headers: headers), timeout);

  static Future<http.Response> _post(
    Uri uri, {
    Map<String, String>? headers,
    Object? body,
    Duration timeout = _requestTimeout,
  }) => _withTimeout(http.post(uri, headers: headers, body: body), timeout);

  static Future<http.Response> _patch(
    Uri uri, {
    Map<String, String>? headers,
    Object? body,
    Duration timeout = _requestTimeout,
  }) => _withTimeout(http.patch(uri, headers: headers, body: body), timeout);

  static Future<http.Response> _delete(
    Uri uri, {
    Map<String, String>? headers,
    Duration timeout = _requestTimeout,
  }) => _withTimeout(http.delete(uri, headers: headers), timeout);

  static Map<String, String> get _authHeaders => <String, String>{
    'Accept': 'application/json',
    if (UserSession.instance.accessToken.isNotEmpty)
      'Authorization': 'Bearer ${UserSession.instance.accessToken}',
  };
  static Map<String, String> get authHeaders => _authHeaders;

  static Map<String, String> get _jsonHeaders => <String, String>{
    ..._authHeaders,
    'Content-Type': 'application/json',
  };

  static Map<String, dynamic>? get currentUser =>
      UserSession.instance.isLoggedIn ? UserSession.instance.raw : null;
  static int? get currentUserId => UserSession.instance.userId;
  static String get currentUserRole => UserSession.instance.role;
  static String get currentUserFullName => UserSession.instance.fullName;
  static String get currentUserEmail => UserSession.instance.email;

  static String get currentUserDepartment => UserSession.instance.department;
  static String get currentUserAridNumber => UserSession.instance.aridNumber;
  static int get currentUserSemester => UserSession.instance.semesterNo;
  static String get currentUserSection => UserSession.instance.sectionName;
  static String get currentUserEmployeeId => UserSession.instance.employeeId;
  static String get currentUserAccessLevel => UserSession.instance.accessLevel;
  static String get currentUserSessionToken =>
      UserSession.instance.sessionToken;

  static Map<String, dynamic> _decodeMap(
    http.Response res,
    String fallbackError,
  ) {
    final dynamic body = res.body.isNotEmpty
        ? jsonDecode(res.body)
        : <String, dynamic>{};
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return body is Map<String, dynamic>
          ? body
          : <String, dynamic>{'data': body};
    }
    final dynamic detail = body is Map ? body['detail'] : null;
    if (res.statusCode == 401) UserSession.instance.clear();
    throw ApiException(
      statusCode: res.statusCode,
      detail: detail?.toString() ?? fallbackError,
    );
  }

  //static int? get currentUserId => currentUser?['user_id'] as int?;

  /// GET /students/{student_id}/dashboard
  static Future<Map<String, dynamic>> getStudentDashboardSummary(
    int studentId,
  ) async {
    final uri = Uri.parse('$baseUrl/students/$studentId/dashboard');
    final response = await _get(
      uri,
      headers: _jsonHeaders,
      //headers: {'Accept': 'application/json'},
    );
    return _decodeMap(response, 'Failed to load dashboard data');
  }

  // ===========================================================================
  // 0. HEALTH CHECK
  // ===========================================================================
  static Future<bool> checkBackendConnection() async {
    try {
      final http.Response res = await http
          .get(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        debugPrint('Connected to Backend & DB: ${res.body}');
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Cannot reach backend: $e');
      return false;
    }
  }

  // ===========================================================================
  // 1. AUTH, PROFILES & NOTIFICATIONS
  // ===========================================================================
  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final http.Response res = await _post(
      Uri.parse('$baseUrl/auth/login'),
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{
        'email': email.trim(),
        'password': password,
      }),
    );
    final Map<String, dynamic> data = _decodeMap(res, 'Login failed');
    UserSession.instance.setUser(data);
    return data;
  }

  static Future<Map<String, dynamic>> getUserProfile(int userId) async {
    final http.Response res = await _get(
      Uri.parse('$baseUrl/users/$userId'),
      headers: _authHeaders,
    );
    final Map<String, dynamic> data = _decodeMap(res, 'Failed to load profile');
    return Map<String, dynamic>.from((data['user'] as Map?) ?? data);
  }

  /// GET /students/{student_id}/profile
  static Future<Map<String, dynamic>> getStudentProfile(int studentId) async {
    final uri = Uri.parse('$baseUrl/students/$studentId/profile');
    final http.Response response = await _get(uri, headers: _authHeaders);
    return _decodeMap(response, 'Failed to load student profile');
  }

  static Future<void> updateUserProfile({
    required int userId,
    required String fullName,
    required String email,
  }) async {
    final http.Response res = await _patch(
      Uri.parse('$baseUrl/users/$userId/profile'),
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{
        'full_name': fullName.trim(),
        'email': email.trim(),
      }),
    );
    _decodeMap(res, 'Failed to update profile');
  }

  static Future<List<Map<String, dynamic>>> getNotifications(int userId) async {
    final http.Response res = await _get(
      Uri.parse('$baseUrl/notifications/$userId'),
      headers: _authHeaders,
    );
    final Map<String, dynamic> data = _decodeMap(
      res,
      'Failed to load notifications',
    );
    return List<Map<String, dynamic>>.from(
      (data['notifications'] as List?) ?? <dynamic>[],
    );
  }

  static Future<void> markNotificationRead(int notificationId) async {
    final http.Response res = await _patch(
      Uri.parse('$baseUrl/notifications/$notificationId/read'),
      headers: _jsonHeaders,
    );
    _decodeMap(res, 'Failed to mark notification read');
  }

  // ===========================================================================
  // 2. ACADEMIC & TOPIC TRACKER
  // ===========================================================================
  static Future<List<Map<String, dynamic>>> getStudentCourses(
    int studentId,
  ) async {
    final http.Response res = await _get(
      Uri.parse('$baseUrl/students/$studentId/courses'),
      headers: _authHeaders,
    );
    final Map<String, dynamic> data = _decodeMap(
      res,
      'Failed to load student courses',
    );
    return List<Map<String, dynamic>>.from(
      (data['courses'] as List?) ?? <dynamic>[],
    );
  }

  static Future<List<Map<String, dynamic>>> getStudentMaterials(
    int studentId,
  ) async {
    final List<Map<String, dynamic>> courses = await getStudentCourses(
      studentId,
    );
    final List<List<Map<String, dynamic>>> materialsByCourse =
        await Future.wait(
          courses.map((course) async {
            final int allocationId = course['allocation_id'] as int;
            final List<Map<String, dynamic>> materials =
                await getAllocationMaterials(
                  allocationId,
                  studentId: studentId,
                );
            return materials
                .map(
                  (material) => <String, dynamic>{
                    ...material,
                    'allocation_id': allocationId,
                    'course_code': course['course_code'],
                    'course_name': course['course_name'],
                  },
                )
                .toList();
          }),
        );
    return materialsByCourse.expand((materials) => materials).toList();
  }

  static Future<Map<String, dynamic>> getStudentPracticeHistory(
    int studentId,
  ) async {
    final response = await _get(
      Uri.parse('$baseUrl/students/$studentId/practice-history'),
      headers: _authHeaders,
    );
    return _decodeMap(response, 'Failed to load practice history');
  }

  /// GET /materials/{material_id}?student_id={studentId}
  static Future<Map<String, dynamic>> getMaterialDetail(
    int materialId, {
    int? studentId,
  }) async {
    final query = studentId != null ? '?student_id=$studentId' : '';
    final uri = Uri.parse('$baseUrl/materials/$materialId$query');
    final response = await _get(uri, headers: _authHeaders);
    return _decodeMap(response, 'Failed to load material');
  }

  static Future<Map<String, dynamic>> getFormattedMaterialContent(
    int materialId,
  ) async {
    final response = await _get(
      Uri.parse('$baseUrl/materials/$materialId/formatted-content'),
      headers: _authHeaders,
    );
    return _decodeMap(response, 'Failed to load formatted material content');
  }

  static Future<List<Map<String, dynamic>>> getMaterialTopics(
    int materialId,
  ) async {
    final response = await _get(
      Uri.parse('$baseUrl/materials/$materialId/topics'),
      headers: _authHeaders,
    );
    final data = _decodeMap(response, 'Failed to load material topics');
    return List<Map<String, dynamic>>.from(data['topics'] as List? ?? const []);
  }

  static Future<List<Map<String, dynamic>>> getMaterialKeypoints(
    int materialId,
  ) async {
    final response = await _get(
      Uri.parse('$baseUrl/materials/$materialId/keypoints'),
      headers: _authHeaders,
    );
    final data = _decodeMap(response, 'Failed to load material key points');
    return List<Map<String, dynamic>>.from(
      data['keypoints'] as List? ?? const [],
    );
  }

  static Future<List<Map<String, dynamic>>> getMaterialSummaries(
    int materialId, {
    String? summaryType,
    int? userId,
  }) async {
    final query = <String, String>{
      if (summaryType != null) 'summary_type': summaryType,
      if (userId != null) 'user_id': '$userId',
    };
    final uri = Uri.parse('$baseUrl/materials/$materialId/summaries')
        .replace(queryParameters: query.isEmpty ? null : query);
    final response = await _get(uri, headers: _authHeaders);
    final data = _decodeMap(response, 'Failed to load material summaries');
    return List<Map<String, dynamic>>.from(
      data['summaries'] as List? ?? const [],
    );
  }

  static Future<List<Map<String, dynamic>>> getMaterialFlashcards(
    int materialId,
  ) async {
    final response = await _get(
      Uri.parse('$baseUrl/materials/$materialId/flashcards'),
      headers: _authHeaders,
    );
    final data = _decodeMap(response, 'Failed to load material flashcards');
    return List<Map<String, dynamic>>.from(
      data['flashcards'] as List? ?? const [],
    );
  }

  static Future<List<Map<String, dynamic>>> getMaterialQuizzes(
    int materialId,
  ) async {
    final response = await _get(
      Uri.parse('$baseUrl/materials/$materialId/quizzes'),
      headers: _authHeaders,
    );
    final data = _decodeMap(response, 'Failed to load material quizzes');
    return List<Map<String, dynamic>>.from(
      data['quizzes'] as List? ?? const [],
    );
  }

  static Future<void> generateMaterialResources(int materialId) async {
    final response = await _post(
      Uri.parse('$baseUrl/materials/$materialId/generate-resources'),
      headers: _jsonHeaders,
      timeout: _generationTimeout,
    );
    _decodeMap(response, 'Failed to prepare material resources');
  }

  static Future<http.Response> downloadMaterial(String downloadPath) async {
    final Uri uri = downloadPath.startsWith('http')
        ? Uri.parse(downloadPath)
        : Uri.parse('$baseUrl$downloadPath');
    final http.Response response = await _get(uri, headers: _authHeaders);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _decodeMap(response, 'Failed to download material');
    }
    return response;
  }

  static Future<List<Map<String, dynamic>>> getTeacherAllocations(
    int teacherId,
  ) async {
    final http.Response res = await _get(
      Uri.parse('$baseUrl/teachers/$teacherId/allocations'),
      headers: _authHeaders,
    );
    final Map<String, dynamic> data = _decodeMap(
      res,
      'Failed to load teacher allocations',
    );
    return List<Map<String, dynamic>>.from(
      (data['allocations'] as List?) ?? <dynamic>[],
    );
  }

  static Future<List<Map<String, dynamic>>> getAllocationTopics(
    int allocationId,
  ) async {
    final http.Response res = await _get(
      Uri.parse('$baseUrl/allocations/$allocationId/topics'),
      headers: _authHeaders,
    );
    final Map<String, dynamic> data = _decodeMap(res, 'Failed to load topics');
    return List<Map<String, dynamic>>.from(
      (data['topics'] as List?) ?? <dynamic>[],
    );
  }

  static Future<void> toggleTopic({
    required int allocationId,
    required int topicId,
    required bool isTaught,
  }) async {
    final http.Response res = await _post(
      Uri.parse('$baseUrl/topics/toggle'),
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{
        'allocation_id': allocationId,
        'topic_id': topicId,
        'is_taught': isTaught,
      }),
    );
    _decodeMap(res, 'Failed to update topic status');
  }

  static Future<void> toggleTopicsBulk({
    required int allocationId,
    required List<int> topicIds,
    required bool isTaught,
  }) async {
    final http.Response res = await _post(
      Uri.parse('$baseUrl/topics/toggle-bulk'),
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{
        'allocation_id': allocationId,
        'topic_ids': topicIds,
        'is_taught': isTaught,
      }),
    );
    _decodeMap(res, 'Failed to bulk update topics');
  }

  // ===========================================================================
  // 3. MATERIALS & MULTIMODAL UPLOADS (Cross-Platform Bytes Upload)
  // ===========================================================================
  static Future<List<Map<String, dynamic>>> getAllocationMaterials(
    int allocationId, {
    int? studentId,
  }) async {
    final String query = studentId != null ? '?student_id=$studentId' : '';
    final http.Response res = await _get(
      Uri.parse('$baseUrl/allocations/$allocationId/materials$query'),
      headers: _authHeaders,
    );
    final Map<String, dynamic> data = _decodeMap(
      res,
      'Failed to load materials',
    );
    return List<Map<String, dynamic>>.from(
      (data['materials'] as List?) ?? <dynamic>[],
    );
  }

  static Future<Map<String, dynamic>> uploadMaterial({
    required int allocationId,
    required int uploadedBy,
    required String title,
    required Uint8List fileBytes,
    required String fileName,
    String fileType = 'pdf',
    int? weekNo,
    int? topicId,
    List<int> topicIds = const [],
    bool requestPublic = false,
  }) async {
    final http.MultipartRequest request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/materials/upload'),
    );
    request.headers.addAll(_authHeaders);
    request.fields['allocation_id'] = allocationId.toString();
    request.fields['uploaded_by'] = uploadedBy.toString();
    request.fields['title'] = title.trim();
    request.fields['file_type'] = fileType;
    request.fields['request_public'] = requestPublic.toString();
    if (weekNo != null) request.fields['week_no'] = weekNo.toString();
    if (topicId != null) request.fields['topic_id'] = topicId.toString();
    if (topicIds.isNotEmpty) request.fields['topic_ids'] = jsonEncode(topicIds);
    request.files.add(
      http.MultipartFile.fromBytes('file', fileBytes, filename: fileName),
    );

    final http.StreamedResponse streamed = await _withTimeout(
      request.send(),
      _generationTimeout,
    );
    final http.Response res = await _withTimeout(
      http.Response.fromStream(streamed),
      _generationTimeout,
    );
    return _decodeMap(res, 'Material upload failed');
  }

  static Future<List<Map<String, dynamic>>> getPendingReviews(
    int teacherId,
  ) async {
    final http.Response res = await _get(
      Uri.parse('$baseUrl/teachers/$teacherId/pending-reviews'),
      headers: _authHeaders,
    );
    final Map<String, dynamic> data = _decodeMap(
      res,
      'Failed to load pending upload requests',
    );
    return List<Map<String, dynamic>>.from(
      (data['requests'] as List?) ?? <dynamic>[],
    );
  }

  static Future<void> reviewStudentUpload({
    required int materialId,
    required bool approve,
    String? feedback,
  }) async {
    final http.Response res = await _post(
      Uri.parse('$baseUrl/materials/$materialId/review'),
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{
        'approve': approve,
        'feedback': feedback,
      }),
    );
    _decodeMap(res, 'Failed to submit review');
  }

  // ===========================================================================
  // 4. AI TUTOR, SUMMARIES, FLASHCARDS & QUIZZES
  // ===========================================================================
  static Future<Map<String, dynamic>> askAiTutor({
    required int userId,
    required int allocationId,
    required String question,
    int? materialId,
  }) async {
    final http.Response res = await _post(
      Uri.parse('$baseUrl/ai/chat'),
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{
        'user_id': userId,
        'allocation_id': allocationId,
        'question': question.trim(),
        'material_id': materialId,
      }),
    );
    return _decodeMap(res, 'AI Tutor failed to respond');
  }

  static Future<Map<String, dynamic>> generateSummary({
    required int userId,
    required int materialId,
    String lengthMode = 'short',
    bool forceRegenerate = false,
  }) async {
    final http.Response res = await _post(
      Uri.parse('$baseUrl/ai/summary'),
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{
        'user_id': userId,
        'material_id': materialId,
        'length_mode': lengthMode,
        'force_regenerate': forceRegenerate,
      }),
      timeout: _generationTimeout,
    );
    return _decodeMap(res, 'Failed to generate summary');
  }

  static Future<List<Map<String, dynamic>>> generateFlashcards({
    required int materialId,
    int count = 6,
    List<String> categories = const [],
    bool forceRegenerate = false,
  }) async {
    final http.Response res = await _post(
      Uri.parse('$baseUrl/ai/flashcards'),
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{
        'material_id': materialId,
        'count': count,
        'categories': categories,
        'force_regenerate': forceRegenerate,
      }),
      timeout: _generationTimeout,
    );
    final Map<String, dynamic> data = _decodeMap(
      res,
      'Failed to generate flashcards',
    );
    return List<Map<String, dynamic>>.from(
      (data['flashcards'] as List?) ?? <dynamic>[],
    );
  }

  static Future<Map<String, dynamic>> generateQuiz({
    required int materialId,
    String title = 'Practice Quiz',
    int numQuestions = 5,
    String quizType = 'adaptive',
    String difficultyLevel = 'Mixed',
    bool forceRegenerate = false,
  }) async {
    final http.Response res = await _post(
      Uri.parse('$baseUrl/ai/quiz/generate'),
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{
        'material_id': materialId,
        'title': title,
        'num_questions': numQuestions,
        'quiz_type': quizType,
        'difficulty_level': difficultyLevel,
        'force_regenerate': forceRegenerate,
      }),
      timeout: _generationTimeout,
    );
    return _decodeMap(res, 'Failed to generate quiz');
  }

  static Future<Map<String, dynamic>> submitQuiz({
    required int studentId,
    required int quizId,
    required List<Map<String, dynamic>> answers,
    required int timeTakenSeconds,
  }) async {
    final http.Response res = await _post(
      Uri.parse('$baseUrl/ai/quiz/submit'),
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{
        'student_id': studentId,
        'quiz_id': quizId,
        'answers': answers,
        'time_taken_seconds': timeTakenSeconds,
      }),
    );
    return _decodeMap(res, 'Failed to submit quiz');
  }

  static Future<Map<String, dynamic>> getStudentStudyProgress(
    int studentId,
  ) async {
    final uri = Uri.parse('$baseUrl/students/$studentId/progress');
    final response = await _get(uri, headers: _authHeaders);
    return _decodeMap(response, 'Failed to load study progress');
  }

  static Future<Map<String, dynamic>> getStudentQuizProgress(
    int studentId,
  ) async {
    final response = await _get(
      Uri.parse('$baseUrl/ai/students/$studentId/progress'),
      headers: _authHeaders,
    );
    return _decodeMap(response, 'Failed to load quiz progress');
  }

  static Future<Map<String, dynamic>> getStudentStudyTime(int studentId) async {
    final response = await _get(
      Uri.parse('$baseUrl/students/$studentId/study-time'),
      headers: _authHeaders,
    );
    return _decodeMap(response, 'Failed to load study time');
  }

  static Future<Map<String, dynamic>> syncStudyTime({
    required int studentId,
    required int addedSeconds,
  }) async {
    final response = await _post(
      Uri.parse('$baseUrl/students/$studentId/study-time/sync'),
      headers: _jsonHeaders,
      body: jsonEncode({'added_seconds': addedSeconds}),
    );
    return _decodeMap(response, 'Failed to sync study time');
  }

  // ===========================================================================
  // 5. ADMIN OVERSIGHT
  // ===========================================================================
  static Future<Map<String, dynamic>> getAdminDashboard() async {
    final http.Response res = await _get(
      Uri.parse('$baseUrl/admin/dashboard'),
      headers: _authHeaders,
    );
    return _decodeMap(res, 'Failed to load admin dashboard');
  }

  static Future<List<Map<String, dynamic>>> getAllUsers() async {
    final http.Response res = await _get(
      Uri.parse('$baseUrl/admin/users'),
      headers: _authHeaders,
    );
    final Map<String, dynamic> data = _decodeMap(res, 'Failed to load users');
    return List<Map<String, dynamic>>.from(
      (data['users'] as List?) ?? <dynamic>[],
    );
  }

  static Future<void> updateUserStatus({
    required int userId,
    required String status,
  }) async {
    final http.Response res = await _patch(
      Uri.parse('$baseUrl/admin/users/$userId/status'),
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{'status': status}),
    );
    _decodeMap(res, 'Failed to update user status');
  }

  static Future<List<Map<String, dynamic>>> getAllAllocations() async {
    final http.Response res = await _get(
      Uri.parse('$baseUrl/admin/allocations'),
      headers: _authHeaders,
    );
    final Map<String, dynamic> data = _decodeMap(
      res,
      'Failed to load allocations',
    );
    return List<Map<String, dynamic>>.from(
      (data['allocations'] as List?) ?? <dynamic>[],
    );
  }

  static Future<List<Map<String, dynamic>>> getAdminMaterials() async {
    final http.Response res = await _get(
      Uri.parse('$baseUrl/admin/materials'),
      headers: _authHeaders,
    );
    final Map<String, dynamic> data = _decodeMap(
      res,
      'Failed to load materials diagnostics',
    );
    return List<Map<String, dynamic>>.from(
      (data['materials'] as List?) ?? <dynamic>[],
    );
  }

  static Future<void> reindexMaterial(int materialId) async {
    final http.Response res = await _post(
      Uri.parse('$baseUrl/admin/materials/$materialId/reindex'),
      headers: _jsonHeaders,
    );
    _decodeMap(res, 'Failed to re-index material');
  }

  /// POST /auth/forgot-password
  static Future<Map<String, dynamic>> requestPasswordReset(
    String identifier,
  ) async {
    final response = await _post(
      Uri.parse('$baseUrl/auth/forgot-password'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'identifier': identifier.trim()}),
    );

    return _decodeMap(response, 'Failed to send reset code');
  }

  /// POST /auth/reset-password
  static Future<void> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    final response = await _post(
      Uri.parse('$baseUrl/auth/reset-password'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email.trim(),
        'otp': otp.trim(),
        'new_password': newPassword,
      }),
    );

    _decodeMap(response, 'Failed to update password');
  }

  /// DELETE /materials/{material_id}?user_id={studentId}
  static Future<void> deleteMaterial(
    int materialId, {
    required int studentId,
  }) async {
    final uri = Uri.parse('$baseUrl/materials/$materialId?user_id=$studentId');
    final response = await _delete(uri, headers: _authHeaders);
    if (response.statusCode == 204) return;
    _decodeMap(response, 'Failed to delete material');
  }
}
