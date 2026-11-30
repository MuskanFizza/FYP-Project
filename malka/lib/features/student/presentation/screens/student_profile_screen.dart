import 'package:flutter/material.dart';
import 'package:malka/core/constants/app_constants.dart';
import 'package:malka/core/data/user_session.dart';
import 'package:malka/core/navigation/app_routes.dart';
import 'package:malka/core/services/api_service.dart';
import 'package:malka/core/services/study_timer_service.dart';
import 'package:malka/core/theme/app_colors.dart';
import 'package:malka/core/widgets/custom_top_app_bar.dart';
import 'package:malka/core/widgets/student_bottom_nav_bar.dart';
import 'package:malka/core/utils/error_mapper.dart';

class StudentProfileScreen extends StatefulWidget {
  final int? studentId;
  final Map<String, dynamic>? initialProfile;

  const StudentProfileScreen({super.key, this.studentId, this.initialProfile});

  @override
  State<StudentProfileScreen> createState() => _StudentProfileScreenState();
}

class _StudentProfileScreenState extends State<StudentProfileScreen> {
  bool _isLoading = true;
  String? _errorMessage;

  Map<String, dynamic> _studentProfile = {};
  Map<String, dynamic> _studentStats = {};
  List<Map<String, dynamic>> _enrolledCourses = [];

  static const List<Map<String, dynamic>> _coursePalettes = [
    {'accent': AppColors.primary, 'tint': AppColors.primaryLight},
    {'accent': AppColors.aiAccent, 'tint': Color(0xFFE0F2FE)},
    {'accent': AppColors.success, 'tint': Color(0xFFDCFCE7)},
    {'accent': Color(0xFFD97706), 'tint': Color(0xFFFEF3C7)},
  ];

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  Future<void> _loadProfileData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final int? activeStudentId =
        widget.studentId ?? UserSession.instance.userId;

    if (activeStudentId == null) {
      setState(() {
        _errorMessage = 'Student session is unavailable. Please sign in again.';
        _isLoading = false;
      });
      return;
    }

    try {
      // Fetch profile + stats and enrolled courses concurrently from backend DB
      final results = await Future.wait([
        ApiService.getStudentProfile(activeStudentId),
        ApiService.getStudentCourses(activeStudentId),
      ]);

      if (!mounted) return;

      final profilePayload = results[0] as Map<String, dynamic>;
      final rawCourses = results[1] as List<Map<String, dynamic>>;

      final Map<String, dynamic> profileData = profilePayload['profile'] is Map
          ? Map<String, dynamic>.from(profilePayload['profile'] as Map)
          : profilePayload;

      final Map<String, dynamic> statsData = profilePayload['stats'] is Map
          ? Map<String, dynamic>.from(profilePayload['stats'] as Map)
          : {};

      // Dynamically assign theme colors without hardcoding course codes
      final formattedCourses = List.generate(rawCourses.length, (index) {
        final course = Map<String, dynamic>.from(rawCourses[index]);
        final palette = _coursePalettes[index % _coursePalettes.length];
        course['accent_color'] = palette['accent'];
        course['tint_color'] = palette['tint'];
        return course;
      });

      // Resolve study time & streak from DB stats (with live StudyTimerService fallback)
      final int totalStudySeconds =
          (statsData['total_active_study_seconds'] as num?)?.toInt() ?? 0;
      final int streakDays =
          (statsData['streak_days'] as num?)?.toInt() ??
          StudyTimerService.instance.currentStreak;

      setState(() {
        _studentProfile = {
          ...?widget.initialProfile,
          ...UserSession.instance.raw,
          ...profileData,
        };
        _enrolledCourses = formattedCourses;
        _studentStats = {
          'courses_count': '${formattedCourses.length}',
          'study_time': _formatStudyHours(totalStudySeconds),
          'streak': '${streakDays}d',
        };
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = ErrorMapper.toUserMessage(error);
        _isLoading = false;
      });
    }
  }

  String _formatStudyHours(int totalSeconds) {
    if (totalSeconds <= 0) return '0h';
    final int hours = totalSeconds ~/ 3600;
    final int minutes = (totalSeconds % 3600) ~/ 60;
    if (hours > 0) return '${hours}h';
    return '${minutes}m';
  }

  String _getInitials(String fullName) {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  void _onBottomNavTap(int index) {
    if (index == 0) {
      Navigator.pushReplacementNamed(context, AppRoutes.studentDashboard);
      return;
    }
    switch (index) {
      case 1:
        Navigator.pushReplacementNamed(context, AppRoutes.studentMaterials);
        break;
      case 2:
        Navigator.pushReplacementNamed(context, AppRoutes.studentAiTutor);
        break;
      case 3:
        Navigator.pushReplacementNamed(context, AppRoutes.studentPractice);
        break;
      case 4:
        Navigator.pushReplacementNamed(context, AppRoutes.studentProgress);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final String fullName =
        (_studentProfile['full_name'] ?? _studentProfile['sname'] ?? '')
            .toString();
    final String rollNumber = (_studentProfile['roll_number'] ?? '').toString();
    final String department =
        (_studentProfile['department'] ?? _studentProfile['dept_name'] ?? '')
            .toString();
    final int? semesterNo = (_studentProfile['semester_no'] as num?)?.toInt();
    final String sectionName = (_studentProfile['section_name'] ?? '')
        .toString();

    final List<String> academicSubtitleParts = [
      if (department.isNotEmpty) department,
      if (semesterNo != null) 'Semester $semesterNo',
      if (sectionName.isNotEmpty) 'Section $sectionName',
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: CustomTopBar(
        title: 'Profile',
        trailing: InkWell(
          onTap: () {
            Navigator.pushNamed(context, AppRoutes.studentSettings);
          },
          borderRadius: BorderRadius.circular(20),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.border, width: 1),
            ),
            child: const Icon(
              Icons.edit_outlined,
              color: AppColors.primary,
              size: 18,
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadProfileData,
          color: AppColors.primary,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.screenPadding,
              vertical: AppConstants.spacingMd,
            ),
            child: _isLoading
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 80),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: AppColors.primary,
                      ),
                    ),
                  )
                : _errorMessage != null
                ? _buildErrorCard()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 2. Hero Student Identity Banner Card
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: AppColors.primaryDark,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              decoration: const BoxDecoration(
                                color: AppColors.primaryLight,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                _getInitials(fullName),
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    fullName.isNotEmpty ? fullName : 'Student',
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (rollNumber.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      rollNumber,
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 12,
                                        fontWeight: FontWeight.w400,
                                        color: Colors.white70,
                                      ),
                                    ),
                                  ],
                                  if (academicSubtitleParts.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      academicSubtitleParts.join(' · '),
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 12,
                                        fontWeight: FontWeight.w400,
                                        color: Colors.white70,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppConstants.spacingMd),

                      // 3. 3-Column Academic Stats Row
                      Row(
                        children: [
                          Expanded(
                            child: _buildStatCard(
                              label: 'COURSES',
                              value:
                                  _studentStats['courses_count'] as String? ??
                                  '${_enrolledCourses.length}',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildStatCard(
                              label: 'STUDY TIME',
                              value:
                                  _studentStats['study_time'] as String? ??
                                  '0h',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildStatCard(
                              label: 'STREAK',
                              value: _studentStats['streak'] as String? ?? '0d',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppConstants.spacingMd),

                      // 4. Enrolled Courses Card (Generic DB-Driven List)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border, width: 1),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Enrolled courses',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () {
                                    Navigator.pushNamed(
                                      context,
                                      AppRoutes.studentMaterials,
                                    );
                                  },
                                  child: const Text(
                                    'View all',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            if (_enrolledCourses.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Center(
                                  child: Text(
                                    'No enrolled courses found',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ),
                              )
                            else
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: _enrolledCourses.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  final course = _enrolledCourses[index];
                                  final Color accentColor =
                                      course['accent_color'] as Color? ??
                                      AppColors.primary;
                                  final Color tintColor =
                                      course['tint_color'] as Color? ??
                                      AppColors.primaryLight;
                                  final String code =
                                      (course['course_code'] ?? '').toString();
                                  final String section =
                                      (course['section_name'] ?? '').toString();

                                  return InkWell(
                                    onTap: () {
                                      Navigator.pushNamed(
                                        context,
                                        AppRoutes.studentCourseMaterials,
                                        arguments: course,
                                      );
                                    },
                                    borderRadius: BorderRadius.circular(10),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                            color: tintColor,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: Icon(
                                            Icons.menu_book_outlined,
                                            color: accentColor,
                                            size: 20,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                (course['course_name'] ?? '')
                                                    .toString(),
                                                style: const TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                  color: AppColors.textPrimary,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                section.isNotEmpty
                                                    ? '$code · Section $section'
                                                    : code,
                                                style: const TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w400,
                                                  color: AppColors.textMuted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          color: accentColor,
                                          size: 20,
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppConstants.spacingMd),

                      // 5. Your Library & History Card
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border, width: 1),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Your library & history',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 14),
                            _buildLibraryRow(
                              icon: Icons.bookmark_border_rounded,
                              label: 'Bookmarks',
                              onTap: () {
                                Navigator.pushNamed(
                                  context,
                                  AppRoutes.studentMaterials,
                                  arguments: {'initialTab': 'Bookmarks'},
                                );
                              },
                            ),
                            const SizedBox(height: 12),
                            _buildLibraryRow(
                              icon: Icons.history_rounded,
                              label: 'Activity history',
                              onTap: () {
                                Navigator.pushNamed(
                                  context,
                                  AppRoutes.studentProgress,
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
      bottomNavigationBar: StudentBottomNav(
        currentIndex: 0,
        onTap: _onBottomNavTap,
      ),
    );
  }

  Widget _buildErrorCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 36,
            color: AppColors.error,
          ),
          const SizedBox(height: 10),
          Text(
            _errorMessage ?? 'Unable to load profile',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: _loadProfileData,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Retry', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard({required String label, required String value}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLibraryRow({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: AppColors.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.primary,
            size: 20,
          ),
        ],
      ),
    );
  }
}
