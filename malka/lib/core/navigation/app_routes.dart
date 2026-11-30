class AppRoutes {
  // Splash & Onboarding
  static const String splash = '/';
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String forgotPassword = '/forgot-password';
  static const String createNewPassword = '/create-new-password';

  // Student Flow
  static const String studentDashboard = '/student/dashboard';
  static const String courseDetail = '/student/course-detail';
  static const String studentSearch = '/student/search';
  static const String studentSearchResults = '/student/search-results';
  static const String studentMaterials = '/student/materials';
  static const String studentCourseMaterials = '/student/course-materials';
  static const String studentNotesViewer = '/student/notes-viewer';
  static const String studentUploadMaterial = '/student/upload-material';
  static const String studentAiTutor = '/student/ai-tutor';
  static const String studentTutorHistory = '/student/tutor-history';
  static const String studentSummaryConfig = '/student/summary-config';
  static const String studentSummaryResult = '/student/summary-result';
  static const String studentQuizConfig = '/student/quiz-config';
  static const String studentQuizQuestion = '/student/quiz-question';
  static const String studentQuizResult = '/student/quiz-result';
  static const String studentFlashcardConfig = '/student/flashcard-config';
  static const String studentFlashcardStudy = '/student/flashcard-study';
  static const String studentProgress = '/student/progress';
  static const String studentNotifications = '/student/notifications';
  static const String studentProfile = '/student/profile';
  static const String studentSettings = '/student/settings';
  static const String studentPractice = '/student/practice';

  // Teacher Flow
  static const String teacherDashboard = '/teacher/dashboard';
  static const String teacherTopicTracker = '/teacher/topic-tracker';
  static const String teacherUploadMaterial = '/teacher/upload-material';
  static const String teacherNotifications = '/teacher/notifications';
  static const String teacherReviewUpload = '/teacher/review-upload';
  static const String teacherProfile = '/teacher/profile';
  static const String teacherEditProfile = '/teacher/edit-profile';

  // Admin Flow
  static const String adminDashboard = '/admin/dashboard';
  static const String adminStudentManagement = '/admin/student-management';
  static const String adminTeacherManagement = '/admin/teacher-management';
  static const String adminTeacherAllocation = '/admin/teacher-allocation';
  static const String adminBulkUpload = '/admin/bulk-upload';
  static const String adminCredentialsUpload = '/admin/credentials-upload';
  static const String adminSettings = '/admin/settings';
}
