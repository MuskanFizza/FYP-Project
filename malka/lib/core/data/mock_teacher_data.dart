import 'package:flutter/foundation.dart';

/// Account-dynamic session & PostgreSQL-aligned mock repository for CurioCortex Teachers.
/// Scoped strictly to:
/// - Machine Learning (CAI-262): Mr. Zahid (AI 4 B), Dr. Mohsin (AI 4 A)
/// - Artificial Intelligence (CSC-203): Mr. Azhar (GC 3 A, GC 3 C, GC 3 F), Mr. Waseem (GC 3 B, GC 3 D, GC 3 E)
class TeacherSession extends ChangeNotifier {
  TeacherSession._internal() {
    _initSession();
  }

  static final TeacherSession instance = TeacherSession._internal();

  /// All 4 Faculty Accounts (PostgreSQL `users` + `teacher_allocations` aligned)
  static final List<Map<String, dynamic>> facultyAccounts = [
    {
      'user_id': 201,
      'full_name': 'Mr. Zahid',
      'initials': 'MZ',
      'designation': 'Assistant Professor',
      'faculty': 'Faculty of Computing',
      'department': 'Department of Computer Science',
      'employee_id': 'FAC-CS-101',
      'email': 'zahid@biit.edu.pk',
      'phone': '+92 300 4112233',
      'bio':
          'Teaching Machine Learning (CAI-262) with a focus on statistical modeling, neural networks, and applied optimization.',
      'semester': 'Fall 2026',
      'allocations': [
        {
          'allocation_id': 301,
          'course_id': 2,
          'course_code': 'CAI-262',
          'short_name': 'ML',
          'course_name': 'Machine Learning',
          'semester_label': 'Semester 4',
          'section_name': 'AI 4 B',
          'materials_count': 18,
        },
      ],
    },
    {
      'user_id': 202,
      'full_name': 'Dr. Mohsin',
      'initials': 'DM',
      'designation': 'Associate Professor',
      'faculty': 'Faculty of Computing',
      'department': 'Department of Computer Science',
      'employee_id': 'FAC-CS-102',
      'email': 'mohsin@biit.edu.pk',
      'phone': '+92 301 5223344',
      'bio':
          'Researching deep learning architectures, gradient optimization, and interpretable machine learning systems.',
      'semester': 'Fall 2026',
      'allocations': [
        {
          'allocation_id': 302,
          'course_id': 2,
          'course_code': 'CAI-262',
          'short_name': 'ML',
          'course_name': 'Machine Learning',
          'semester_label': 'Semester 4',
          'section_name': 'AI 4 A',
          'materials_count': 21,
        },
      ],
    },
    {
      'user_id': 203,
      'full_name': 'Mr. Azhar',
      'initials': 'MA',
      'designation': 'Lecturer',
      'faculty': 'Faculty of Computing',
      'department': 'Department of Computer Science',
      'employee_id': 'FAC-CS-103',
      'email': 'azhar@biit.edu.pk',
      'phone': '+92 302 6334455',
      'bio':
          'Teaching Artificial Intelligence (CSC-203) covering heuristic search, constraint satisfaction, and probabilistic reasoning.',
      'semester': 'Fall 2026',
      'allocations': [
        {
          'allocation_id': 303,
          'course_id': 1,
          'course_code': 'CSC-203',
          'short_name': 'AI',
          'course_name': 'Artificial Intelligence',
          'semester_label': 'Semester 3',
          'section_name': 'GC 3 A',
          'materials_count': 16,
        },
        {
          'allocation_id': 304,
          'course_id': 1,
          'course_code': 'CSC-203',
          'short_name': 'AI',
          'course_name': 'Artificial Intelligence',
          'semester_label': 'Semester 3',
          'section_name': 'GC 3 C',
          'materials_count': 16,
        },
        {
          'allocation_id': 305,
          'course_id': 1,
          'course_code': 'CSC-203',
          'short_name': 'AI',
          'course_name': 'Artificial Intelligence',
          'semester_label': 'Semester 3',
          'section_name': 'GC 3 F',
          'materials_count': 16,
        },
      ],
    },
    {
      'user_id': 204,
      'full_name': 'Mr. Waseem',
      'initials': 'MW',
      'designation': 'Lecturer',
      'faculty': 'Faculty of Computing',
      'department': 'Department of Computer Science',
      'employee_id': 'FAC-CS-104',
      'email': 'waseem@biit.edu.pk',
      'phone': '+92 303 7445566',
      'bio':
          'Passionate about classical AI planning, Bayesian networks, and hands-on agent simulations.',
      'semester': 'Fall 2026',
      'allocations': [
        {
          'allocation_id': 306,
          'course_id': 1,
          'course_code': 'CSC-203',
          'short_name': 'AI',
          'course_name': 'Artificial Intelligence',
          'semester_label': 'Semester 3',
          'section_name': 'GC 3 B',
          'materials_count': 15,
        },
        {
          'allocation_id': 307,
          'course_id': 1,
          'course_code': 'CSC-203',
          'short_name': 'AI',
          'course_name': 'Artificial Intelligence',
          'semester_label': 'Semester 3',
          'section_name': 'GC 3 D',
          'materials_count': 15,
        },
        {
          'allocation_id': 308,
          'course_id': 1,
          'course_code': 'CSC-203',
          'short_name': 'AI',
          'course_name': 'Artificial Intelligence',
          'semester_label': 'Semester 3',
          'section_name': 'GC 3 E',
          'materials_count': 15,
        },
      ],
    },
  ];

  late Map<String, dynamic> _currentTeacher;

  /// Per-allocation syllabus modules & topics (`allocation_id` -> List of Modules)
  /// Ensures each section tracks `is_taught` completely independently!
  final Map<int, List<Map<String, dynamic>>> _sectionTopicsByAllocation = {};

  void _initSession() {
    // Default active teacher (Mr. Azhar with 3 AI sections; can switch to any of the 4 accounts)
    _currentTeacher = _deepCopyTeacher(facultyAccounts[2]);
    _seedAllAllocationTopics();
  }

  Map<String, dynamic> _deepCopyTeacher(Map<String, dynamic> source) {
    final copy = Map<String, dynamic>.from(source);
    copy['allocations'] = (source['allocations'] as List)
        .map((a) => Map<String, dynamic>.from(a as Map))
        .toList();
    return copy;
  }

  void _seedAllAllocationTopics() {
    if (_sectionTopicsByAllocation.isNotEmpty) return;

    for (final teacher in facultyAccounts) {
      final allocations = teacher['allocations'] as List;
      for (int i = 0; i < allocations.length; i++) {
        final alloc = allocations[i] as Map<String, dynamic>;
        final int allocationId = alloc['allocation_id'] as int;
        final String courseCode = alloc['course_code'] as String;

        if (courseCode == 'CAI-262') {
          _sectionTopicsByAllocation[allocationId] = [
            {
              'module_id': 10,
              'lecture_code': 'ML-Wk-03-Lec-5-6-NN',
              'module_title': 'Week 03: Neural Networks & Optimization',
              'topics': [
                {
                  'topic_id': 101,
                  'title': 'Perceptron & Multi-Layer Neural Networks',
                  'is_taught': true,
                  'taught_at': '2026-10-04',
                },
                {
                  'topic_id': 102,
                  'title': 'Backpropagation & Gradient Descent',
                  'is_taught': true,
                  'taught_at': '2026-10-06',
                },
                {
                  'topic_id': 103,
                  'title': 'Activation Functions (ReLU, Sigmoid, Softmax)',
                  'is_taught': allocationId == 302, // Dr. Mohsin ahead by 1 topic
                  'taught_at': allocationId == 302 ? '2026-10-08' : null,
                },
                {
                  'topic_id': 104,
                  'title': 'Regularization, Dropout & Overfitting Control',
                  'is_taught': false,
                  'taught_at': null,
                },
              ],
            },
            {
              'module_id': 11,
              'lecture_code': 'ML-Wk-04-Lec-7-8-Supervised',
              'module_title': 'Week 04: Supervised Classification Models',
              'topics': [
                {
                  'topic_id': 105,
                  'title': 'Logistic Regression & Cross-Entropy Loss',
                  'is_taught': true,
                  'taught_at': '2026-10-10',
                },
                {
                  'topic_id': 106,
                  'title': 'Support Vector Machines (SVM) & Kernels',
                  'is_taught': false,
                  'taught_at': null,
                },
                {
                  'topic_id': 107,
                  'title': 'Decision Trees & Random Forest Ensembles',
                  'is_taught': false,
                  'taught_at': null,
                },
              ],
            },
          ];
        } else {
          // CSC-203 Artificial Intelligence
          _sectionTopicsByAllocation[allocationId] = [
            {
              'module_id': 20,
              'lecture_code': 'AI-Wk-03-Lec-5-6-Search',
              'module_title': 'Week 03: Informed Search & Heuristics',
              'topics': [
                {
                  'topic_id': 201,
                  'title': 'Greedy Best-First Search & Heuristic Design',
                  'is_taught': true,
                  'taught_at': '2026-10-03',
                },
                {
                  'topic_id': 202,
                  'title': 'A* Search Algorithm & Admissibility',
                  'is_taught': true,
                  'taught_at': '2026-10-05',
                },
                {
                  'topic_id': 203,
                  'title': 'Constraint Satisfaction Problems (CSP)',
                  'is_taught': i == 0, // First section ahead by 1 topic
                  'taught_at': i == 0 ? '2026-10-07' : null,
                },
                {
                  'topic_id': 204,
                  'title': 'Adversarial Search: Minimax & Alpha-Beta Pruning',
                  'is_taught': false,
                  'taught_at': null,
                },
              ],
            },
            {
              'module_id': 21,
              'lecture_code': 'AI-Wk-04-Lec-7-8-Bayes',
              'module_title': 'Week 04: Probabilistic Reasoning & Bayes',
              'topics': [
                {
                  'topic_id': 205,
                  'title': 'Bayes’ Theorem & Conditional Independence',
                  'is_taught': true,
                  'taught_at': '2026-10-09',
                },
                {
                  'topic_id': 206,
                  'title': 'Bayesian Belief Networks (DAG Inference)',
                  'is_taught': false,
                  'taught_at': null,
                },
              ],
            },
          ];
        }
      }
    }
  }

  Map<String, dynamic> get currentTeacher => _currentTeacher;

  List<Map<String, dynamic>> get allocations =>
      List<Map<String, dynamic>>.from(_currentTeacher['allocations'] as List);

  /// Distinct courses assigned to the logged-in teacher
  List<Map<String, dynamic>> get uniqueCourses {
    final Map<String, Map<String, dynamic>> grouped = {};
    for (final alloc in allocations) {
      final code = alloc['course_code'] as String;
      if (!grouped.containsKey(code)) {
        grouped[code] = {
          'course_id': alloc['course_id'],
          'course_code': code,
          'short_name': alloc['short_name'],
          'course_name': alloc['course_name'],
          'semester_label': alloc['semester_label'],
          'sections': <Map<String, dynamic>>[],
        };
      }
      (grouped[code]!['sections'] as List<Map<String, dynamic>>).add(alloc);
    }
    return grouped.values.toList();
  }

  int get totalCoursesCount => uniqueCourses.length;

  int get totalSectionsCount => allocations.length;

  int get totalMaterialsCount => allocations.fold<int>(
        0,
        (sum, item) => sum + (item['materials_count'] as int? ?? 0),
      );

  /// Switch active teacher account (supports previewing Mr. Zahid, Dr. Mohsin, Mr. Azhar, Mr. Waseem)
  void switchTeacherByEmail(String email) {
    final found = facultyAccounts.firstWhere(
      (t) => t['email'] == email,
      orElse: () => facultyAccounts.first,
    );
    _currentTeacher = _deepCopyTeacher(found);
    notifyListeners();
  }

  void switchTeacherByUserId(int userId) {
    final found = facultyAccounts.firstWhere(
      (t) => t['user_id'] == userId,
      orElse: () => facultyAccounts.first,
    );
    _currentTeacher = _deepCopyTeacher(found);
    notifyListeners();
  }

  /// Update editable fields from EditTeacherProfileScreen
  void updateProfile({
    required String fullName,
    required String email,
    required String phone,
    required String bio,
  }) {
    _currentTeacher['full_name'] = fullName.trim();
    _currentTeacher['email'] = email.trim();
    _currentTeacher['phone'] = phone.trim();
    _currentTeacher['bio'] = bio.trim();

    final parts = fullName.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      _currentTeacher['initials'] =
          '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    } else if (parts.isNotEmpty && parts[0].isNotEmpty) {
      _currentTeacher['initials'] = parts[0].substring(0, 1).toUpperCase();
    }
    notifyListeners();
  }

  /// Get syllabus modules & topics for a specific section (`allocation_id`)
  List<Map<String, dynamic>> getModulesForAllocation(int allocationId) {
    return _sectionTopicsByAllocation[allocationId] ?? [];
  }

  /// Calculate taught percentage (0-100) for a specific section (`allocation_id`)
  int getTaughtPercentageForAllocation(int allocationId) {
    final modules = getModulesForAllocation(allocationId);
    int total = 0;
    int taught = 0;
    for (final mod in modules) {
      final topics = mod['topics'] as List;
      for (final t in topics) {
        total++;
        if (t['is_taught'] == true) taught++;
      }
    }
    if (total == 0) return 0;
    return ((taught / total) * 100).round();
  }

  /// Toggle a single topic's `is_taught` state for a specific section (`allocation_id`)
  void toggleTopic({
    required int allocationId,
    required int moduleId,
    required int topicId,
    required bool isTaught,
  }) {
    final modules = _sectionTopicsByAllocation[allocationId];
    if (modules == null) return;

    for (final mod in modules) {
      if (mod['module_id'] == moduleId) {
        final topics = mod['topics'] as List<Map<String, dynamic>>;
        for (final topic in topics) {
          if (topic['topic_id'] == topicId) {
            topic['is_taught'] = isTaught;
            topic['taught_at'] =
                isTaught ? DateTime.now().toIso8601String() : null;
            break;
          }
        }
      }
    }
    notifyListeners();
  }

  /// Master switch: toggle ALL topics inside a module for a specific section (`allocation_id`)
  void toggleModule({
    required int allocationId,
    required int moduleId,
    required bool isTaught,
  }) {
    final modules = _sectionTopicsByAllocation[allocationId];
    if (modules == null) return;

    for (final mod in modules) {
      if (mod['module_id'] == moduleId) {
        final topics = mod['topics'] as List<Map<String, dynamic>>;
        for (final topic in topics) {
          topic['is_taught'] = isTaught;
          topic['taught_at'] =
              isTaught ? DateTime.now().toIso8601String() : null;
        }
      }
    }
    notifyListeners();
  }

  /// Increment material count when teacher uploads new material to one or all sections
  void recordUploadedMaterial({
    required String courseCode,
    int? targetAllocationId, // null = Broadcast to all sections of that course
  }) {
    for (final alloc in allocations) {
      if (alloc['course_code'] == courseCode) {
        if (targetAllocationId == null ||
            alloc['allocation_id'] == targetAllocationId) {
          alloc['materials_count'] =
              (alloc['materials_count'] as int? ?? 0) + 1;
        }
      }
    }
    notifyListeners();
  }
}