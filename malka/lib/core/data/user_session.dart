class UserSession {
  UserSession._();
  static final UserSession instance = UserSession._();

  Map<String, dynamic> _user = {};
  String _accessToken = '';

  void setUser(Map<String, dynamic> loginResponse) {
    _accessToken = (loginResponse['access_token'] ?? '').toString().trim();
    if (loginResponse['user'] is Map<String, dynamic>) {
      _user = Map<String, dynamic>.from(loginResponse['user']);
    } else {
      _user = Map<String, dynamic>.from(loginResponse);
    }
  }

  void clear() {
    _user = {};
    _accessToken = '';
  }

  bool get isLoggedIn => _user.isNotEmpty && userId != null;

  // Common fields (all roles)
  int? get userId =>
      _user['user_id'] as int? ??
      _user['student_id'] as int? ??
      _user['teacher_id'] as int? ??
      _user['admin_id'] as int?;

  String get role => (_user['role'] ?? '').toString().trim().toLowerCase();
  String get email => (_user['email'] ?? '').toString().trim();

  String get fullName =>
      (_user['full_name'] ??
              _user['sname'] ??
              _user['tname'] ??
              _user['aname'] ??
              _user['name'] ??
              '')
          .toString()
          .trim();

  String get department =>
      (_user['dept_name'] ?? _user['department'] ?? '').toString().trim();

  // Student-specific fields
  String get aridNumber =>
      (_user['roll_number'] ?? _user['arid_number'] ?? '').toString().trim();
  int get semesterNo => (_user['semester_no'] as int?) ?? 0;
  String get sectionName => (_user['section_name'] ?? '').toString().trim();

  // Teacher-specific fields
  String get employeeId => (_user['employee_id'] ?? '').toString().trim();

  // Admin-specific fields
  String get accessLevel => (_user['access_level'] ?? '').toString().trim();

  Map<String, dynamic> get raw => Map<String, dynamic>.unmodifiable(_user);

  String get accessToken => _accessToken;
  String get sessionToken => accessToken;
}

// class UserSession {
//   UserSession._();
//   static final UserSession instance = UserSession._();

//   Map<String, dynamic> _user = {};

//   void setUser(Map<String, dynamic> loginResponse) {
//     // Handles both flat JSON and nested {"user": {...}} responses
//     if (loginResponse['user'] is Map<String, dynamic>) {
//       _user = Map<String, dynamic>.from(loginResponse['user']);
//     } else {
//       _user = Map<String, dynamic>.from(loginResponse);
//     }
//   }

//   void clear() => _user = {};

//   int? get userId => _user['user_id'] as int? ?? _user['student_id'] as int?;

//   String get fullName =>
//       (_user['full_name'] ?? _user['sname'] ?? _user['name'] ?? '').toString().trim();

//   String get aridNumber =>
//       (_user['roll_number'] ?? _user['arid_number'] ?? '').toString().trim();
// }
