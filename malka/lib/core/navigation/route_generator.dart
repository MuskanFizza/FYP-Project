import 'package:flutter/material.dart';
import 'package:malka/features/student/presentation/screens/notes_viewer_screen.dart';
import 'package:malka/features/student/presentation/screens/global_search_screen.dart';
import 'package:malka/features/student/presentation/screens/practice_tools_screen.dart';
import 'package:malka/features/student/presentation/screens/student_profile_screen.dart';
import 'package:malka/features/student/presentation/screens/summary_result_screen.dart';
import 'package:malka/features/teacher/presentation/screens/edit_teacher_profile_screen.dart';
import 'package:malka/features/teacher/presentation/screens/teacher_notifications_screen.dart';
import 'package:malka/features/teacher/presentation/screens/teacher_profile_screen.dart';
import 'package:malka/features/teacher/presentation/screens/teacher_review_upload_screen.dart';
import 'package:malka/features/teacher/presentation/screens/teacher_topic_tracker_screen.dart';
import 'package:malka/features/teacher/presentation/screens/teacher_upload_screen.dart';

import '../theme/app_colors.dart';
import '../widgets/custom_top_app_bar.dart';
import 'app_routes.dart';

// Import existing auth screens
import '../../features/authentication/presentation/screens/splash_screen.dart';
import '../../features/authentication/presentation/screens/onboarding_screen.dart';
import '../../features/authentication/presentation/screens/login_screen.dart';
import '../../features/authentication/presentation/screens/forgot_password_screen.dart';
import '../../features/authentication/presentation/screens/create_new_password_screen.dart';

// Import dashboards
import '../../features/dashboard/student_dashboard.dart';
import '../../features/dashboard/teacher_dashboard.dart';
import '../../features/dashboard/admin_dashboard.dart';

// Import student screens
import '../../features/student/presentation/screens/materials_courses_screen.dart';
import '../../features/student/presentation/screens/course_materials_screen.dart';
import '../../features/student/presentation/screens/add_material_screen.dart';
import '../../features/student/presentation/screens/ai_tutor_screen.dart';
import '../../features/student/presentation/screens/quiz_config_screen.dart';
import '../../features/student/presentation/screens/quiz_question_screen.dart';
import '../../features/student/presentation/screens/quiz_result_screen.dart';
import '../../features/student/presentation/screens/summary_screen.dart';
import '../../features/student/presentation/screens/progress_screen.dart';
import '../../features/student/presentation/screens/flashcard_study_screen.dart';
import '../../features/student/presentation/screens/generate_flashcards_screen.dart';
import '../../features/student/presentation/screens/notifications_screen.dart';
import '../../features/student/presentation/screens/settings_screen.dart';

class RouteGenerator {
  static Route<dynamic> generateRoute(RouteSettings settings) {
    final args = settings.arguments;

    switch (settings.name) {
      // Entry & Auth
      case AppRoutes.splash:
        return MaterialPageRoute(builder: (_) => const SplashScreen());

      case AppRoutes.onboarding:
        return MaterialPageRoute(builder: (_) => const OnboardingScreen());

      case AppRoutes.login:
        return MaterialPageRoute(builder: (_) => const LoginScreen());

      case AppRoutes.forgotPassword:
        return MaterialPageRoute(builder: (_) => const ForgotPasswordScreen());

      case AppRoutes.createNewPassword:
        final email = (args is Map && args['email'] is String)
            ? args['email'] as String
            : '2023-arid-1259@biit.edu.pk';
        return MaterialPageRoute(
          builder: (_) => CreateNewPasswordScreen(email: email),
        );

      // Student Flow
      case AppRoutes.studentDashboard:
        return MaterialPageRoute(
          builder: (_) => const StudentDashboardScreen(),
        );

      case AppRoutes.studentPractice:
        return MaterialPageRoute(builder: (_) => const PracticeToolsScreen());

      case AppRoutes.studentSearch:
        return MaterialPageRoute(builder: (_) => const GlobalSearchScreen());

      case AppRoutes.studentSearchResults:
        final query = (args is Map && args['query'] is String)
            ? args['query'] as String
            : (args is String ? args : '');
        return MaterialPageRoute(
          builder: (_) => GlobalSearchScreen(initialQuery: query),
        );

      case AppRoutes.courseDetail:
        return MaterialPageRoute(
          builder: (_) => PlaceholderScreen(
            title: 'Course Detail',
            subtitle: args is Map
                ? args['name'] ?? 'Course Details'
                : 'Screen 09 · Course Modules',
          ),
        );

      // case AppRoutes.studentSearch:
      //   return MaterialPageRoute(
      //     builder: (_) => const PlaceholderScreen(
      //       title: 'Global Search',
      //       subtitle: 'Screen 10 · Recent searches & keywords',
      //     ),
      //   );

      // case AppRoutes.studentSearchResults:
      //   return MaterialPageRoute(
      //     builder: (_) => const PlaceholderScreen(
      //       title: 'Search Results',
      //       subtitle: 'Screen 11 · Filtered lecture materials',
      //     ),
      //   );

      case AppRoutes.studentMaterials:
        return MaterialPageRoute(
          builder: (_) => const MaterialsCoursesScreen(),
        );

      case AppRoutes.studentCourseMaterials:
        final cmArgs = args is Map ? args : <String, dynamic>{};
        return MaterialPageRoute(
          builder: (_) => CourseMaterialsScreen(
            courseName: cmArgs['courseName'] as String? ?? 'Course Materials',
            courseCode: cmArgs['courseCode'] as String? ?? '',
          ),
        );

      case AppRoutes.studentNotesViewer:
        final materialArgs = settings.arguments is Map<String, dynamic>
            ? settings.arguments as Map<String, dynamic>
            : (settings.arguments is Map
                  ? Map<String, dynamic>.from(settings.arguments as Map)
                  : null);
        return MaterialPageRoute(
          builder: (_) => NotesViewerScreen(materialData: materialArgs),
        );

      case AppRoutes.studentUploadMaterial:
        final uploadArgs = args is Map ? Map<String, dynamic>.from(args) : null;
        return MaterialPageRoute(
          builder: (_) => AddMaterialScreen(initialArgs: uploadArgs),
        );

      case AppRoutes.studentAiTutor:
        return MaterialPageRoute(builder: (_) => const AiTutorScreen());

      case AppRoutes.studentTutorHistory:
        return MaterialPageRoute(
          builder: (_) => const PlaceholderScreen(
            title: 'Tutor Chat History',
            subtitle: 'Screen 8c · Past AI conversations',
          ),
        );

      // case AppRoutes.studentSummaryConfig:
      //   return MaterialPageRoute(
      //     builder: (_) => const SummaryScreen(),
      //   );

      // case AppRoutes.studentSummaryResult:
      //   return MaterialPageRoute(
      //     builder: (_) => const SummaryScreen(),
      //   );

      case AppRoutes.studentSummaryConfig:
        final materialArgs = args is Map<String, dynamic> ? args : null;
        return MaterialPageRoute(
          builder: (_) => SummaryConfigScreen(initialMaterial: materialArgs),
        );
      case AppRoutes.studentSummaryResult:
        final summaryArgs = args is Map<String, dynamic> ? args : null;
        return MaterialPageRoute(
          builder: (_) => SummaryResultScreen(summaryData: summaryArgs),
        );

      case AppRoutes.studentQuizConfig:
        return MaterialPageRoute(builder: (_) => const QuizConfigScreen());

      case AppRoutes.studentQuizQuestion:
        final quizArgs = args is Map ? Map<String, dynamic>.from(args) : null;
        return MaterialPageRoute(
          builder: (_) => QuizQuestionScreen(quizData: quizArgs),
        );

      case AppRoutes.studentQuizResult:
        final qrArgs = args is Map ? args : <String, dynamic>{};
        return MaterialPageRoute(
          builder: (_) => QuizResultScreen(
            score: (qrArgs['score'] as num?)?.toInt() ?? 0,
            total: (qrArgs['total'] as num?)?.toInt() ?? 0,
            quizConfig: qrArgs['quiz_config'] is Map
                ? Map<String, dynamic>.from(qrArgs['quiz_config'] as Map)
                : null,
          ),
        );

      case AppRoutes.studentFlashcardConfig:
        return MaterialPageRoute(
          builder: (_) => const GenerateFlashcardsScreen(),
        );

      case AppRoutes.studentFlashcardStudy:
        final deckArgs = args is Map<String, dynamic>
            ? args
            : (args is Map ? Map<String, dynamic>.from(args) : null);
        return MaterialPageRoute(
          builder: (_) => FlashcardStudyScreen(deckData: deckArgs),
        );

      case AppRoutes.studentProgress:
        return MaterialPageRoute(builder: (_) => const ProgressScreen());

      case AppRoutes.studentNotifications:
        return MaterialPageRoute(
          builder: (_) => const StudentNotificationsScreen(),
        );

      // case AppRoutes.studentProfile:
      //   return MaterialPageRoute(
      //     builder: (_) => const PlaceholderScreen(
      //       title: 'Student Profile',
      //       subtitle: 'Screen 27 · Academic profile & library',
      //     ),
      //   );

      case AppRoutes.studentProfile:
        final profileArgs = args is Map<String, dynamic> ? args : null;
        return MaterialPageRoute(
          builder: (_) => StudentProfileScreen(initialProfile: profileArgs),
        );

      case AppRoutes.studentSettings:
        return MaterialPageRoute(builder: (_) => const SettingsScreen());

      // Teacher Flow

      case AppRoutes.teacherDashboard:
        return MaterialPageRoute(
          builder: (_) => const TeacherDashboardScreen(),
        );

      case AppRoutes.teacherTopicTracker:
        final trackerArgs = args is Map<String, dynamic>
            ? args
            : (args is Map ? Map<String, dynamic>.from(args) : null);
        return MaterialPageRoute(
          builder: (_) =>
              TeacherTopicTrackerScreen(initialAllocation: trackerArgs),
        );

      case AppRoutes.teacherUploadMaterial:
        final uploadArgs = args is Map<String, dynamic>
            ? args
            : (args is Map ? Map<String, dynamic>.from(args) : null);
        return MaterialPageRoute(
          builder: (_) => TeacherUploadScreen(initialArgs: uploadArgs),
        );

      case AppRoutes.teacherNotifications:
        return MaterialPageRoute(
          builder: (_) => const TeacherNotificationsScreen(),
        );

      case AppRoutes.teacherReviewUpload:
        final reviewArgs = args is Map<String, dynamic>
            ? args
            : (args is Map ? Map<String, dynamic>.from(args) : null);
        return MaterialPageRoute(
          builder: (_) => TeacherReviewUploadScreen(requestData: reviewArgs),
        );

      case AppRoutes.teacherProfile:
        return MaterialPageRoute(builder: (_) => const TeacherProfileScreen());

      case AppRoutes.teacherEditProfile:
        return MaterialPageRoute(
          builder: (_) => const EditTeacherProfileScreen(),
        );

      // case AppRoutes.teacherTopicTracker:
      //   return MaterialPageRoute(
      //     builder: (_) => const PlaceholderScreen(
      //       title: 'Topic Tracker',
      //       subtitle: 'Teacher Screen 02 · Mark taught topics',
      //     ),
      //   );

      // case AppRoutes.teacherUploadMaterial:
      //   return MaterialPageRoute(
      //     builder: (_) => const PlaceholderScreen(
      //       title: 'Upload Material (Teacher)',
      //       subtitle: 'Teacher Screen 03 · Section broadcast',
      //     ),
      //   );

      // case AppRoutes.teacherNotifications:
      //   return MaterialPageRoute(
      //     builder: (_) => const PlaceholderScreen(
      //       title: 'Teacher Notifications',
      //       subtitle: 'Teacher Screen 04 · Processing & class alerts',
      //     ),
      //   );

      // case AppRoutes.teacherReviewUpload:
      //   return MaterialPageRoute(
      //     builder: (_) => const PlaceholderScreen(
      //       title: 'Review Student Upload',
      //       subtitle: 'Teacher Screen 05 · Approve/Decline public request',
      //     ),
      //   );

      // case AppRoutes.teacherProfile:
      //   return MaterialPageRoute(
      //     builder: (_) => const PlaceholderScreen(
      //       title: 'Teacher Profile',
      //       subtitle: 'Teacher Screen 06 · Faculty information',
      //     ),
      //   );

      // case AppRoutes.teacherEditProfile:
      //   return MaterialPageRoute(
      //     builder: (_) => const PlaceholderScreen(
      //       title: 'Edit Teacher Profile',
      //       subtitle: 'Teacher Screen 07 · Bio & contact updates',
      //     ),
      //   );

      // Admin Flow
      case AppRoutes.adminDashboard:
        return MaterialPageRoute(builder: (_) => const AdminDashboardScreen());

      case AppRoutes.adminStudentManagement:
        return MaterialPageRoute(
          builder: (_) => const PlaceholderScreen(
            title: 'Student Management',
            subtitle: 'Admin Screen 02 · Manual student enrollment',
          ),
        );

      case AppRoutes.adminTeacherManagement:
        return MaterialPageRoute(
          builder: (_) => const PlaceholderScreen(
            title: 'Teacher Management',
            subtitle: 'Admin Screen 03 · Create faculty accounts',
          ),
        );

      case AppRoutes.adminTeacherAllocation:
        return MaterialPageRoute(
          builder: (_) => const PlaceholderScreen(
            title: 'Teacher Allocation',
            subtitle: 'Admin Screen 04 · Assign faculty to classes',
          ),
        );

      case AppRoutes.adminBulkUpload:
        return MaterialPageRoute(
          builder: (_) => const PlaceholderScreen(
            title: 'Bulk Account Upload',
            subtitle: 'Admin Screen 05 · Excel/CSV processing',
          ),
        );

      case AppRoutes.adminCredentialsUpload:
        return MaterialPageRoute(
          builder: (_) => const PlaceholderScreen(
            title: 'Credentials Upload',
            subtitle: 'Admin Screen 06 · Account security & sync',
          ),
        );

      case AppRoutes.adminSettings:
        return MaterialPageRoute(
          builder: (_) => const PlaceholderScreen(
            title: 'Admin Settings',
            subtitle: 'Admin Screen 07 · Appearance & preferences',
          ),
        );

      default:
        return MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: const CustomTopBar(title: 'Not Found'),
            body: Center(child: Text('No route defined for ${settings.name}')),
          ),
        );
    }
  }
}

/// Fallback / preview placeholder during development
class PlaceholderScreen extends StatelessWidget {
  final String title;
  final String subtitle;

  const PlaceholderScreen({
    super.key,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: CustomTopBar(title: title),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.auto_awesome,
                  color: AppColors.primary,
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
