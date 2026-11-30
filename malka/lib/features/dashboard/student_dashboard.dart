import 'package:flutter/material.dart';
import 'package:malka/core/constants/app_constants.dart';
import 'package:malka/core/data/user_session.dart';
import 'package:malka/core/navigation/app_routes.dart';
import 'package:malka/core/services/api_service.dart';
import 'package:malka/core/services/last_opened_material.dart';
import 'package:malka/core/services/study_timer_service.dart';
import 'package:malka/core/theme/app_colors.dart';
import 'package:malka/core/utils/error_mapper.dart';
import 'package:malka/core/widgets/student_bottom_nav_bar.dart';
import 'package:malka/core/widgets/student_left_drawer.dart';
import 'package:malka/features/student/presentation/screens/widgets/study_time_card.dart';

class StudentDashboardScreen extends StatefulWidget {
  const StudentDashboardScreen({super.key});

  @override
  State<StudentDashboardScreen> createState() => _StudentDashboardScreenState();
}

class _StudentDashboardScreenState extends State<StudentDashboardScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final int _currentNavIndex = 0;

  // Live database states
  bool _isLoadingDashboard = true;
  String? _dashboardErrorMessage;

  List<Map<String, dynamic>> _enrolledCourses = [];
  Map<String, dynamic>? _activeSession; // from `sessions` table
  Map<String, dynamic>? _lastOpenedMaterial;
  List<Map<String, dynamic>> _recentMaterials = []; // from `materials` table

  @override
  void initState() {
    super.initState();
    _fetchDashboardData();
  }

  Future<void> _fetchDashboardData() async {
    setState(() {
      _isLoadingDashboard = true;
      _dashboardErrorMessage = null;
    });

    final int? studentId = UserSession.instance.userId;
    if (studentId == null) {
      setState(() {
        _dashboardErrorMessage =
            'Student session is unavailable. Please sign in again.';
        _isLoadingDashboard = false;
      });
      return;
    }

    try {
      final results = await Future.wait([
        ApiService.getStudentCourses(studentId),
        ApiService.getStudentDashboardSummary(studentId),
      ]);

      if (!mounted) return;

      final courses = results[0] as List<Map<String, dynamic>>;
      final summary = results[1] as Map<String, dynamic>;
      final lastOpenedMaterial = await LastOpenedMaterial.read(studentId);
      if (!mounted) return;

      setState(() {
        _enrolledCourses = courses;
        _activeSession = summary['session'] as Map<String, dynamic>?;
        _lastOpenedMaterial = lastOpenedMaterial;
        _recentMaterials = (summary['recent_materials'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _isLoadingDashboard = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _dashboardErrorMessage = ErrorMapper.toUserMessage(e);
        _isLoadingDashboard = false;
      });
    }
  }

  String _formatRelativeDate(String? isoDate) {
    if (isoDate == null || isoDate.isEmpty) return '';
    final parsed = DateTime.tryParse(isoDate);
    if (parsed == null) return isoDate;
    final diff = DateTime.now().difference(parsed);
    if (diff.inMinutes < 60) return '${diff.inMinutes.clamp(1, 59)}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    return '${diff.inDays}d ago';
  }

  void _onBottomNavTap(int index) {
    if (index == _currentNavIndex) return;

    switch (index) {
      case 0:
        break;
      case 1:
        Navigator.pushNamed(context, AppRoutes.studentMaterials);
        break;
      case 2:
        Navigator.pushNamed(context, AppRoutes.studentAiTutor);
        break;
      case 3:
        Navigator.pushNamed(context, AppRoutes.studentPractice);
        break;
      case 4:
        Navigator.pushNamed(context, AppRoutes.studentProgress);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = UserSession.instance.raw;

    final String studentName =
        (currentUser['full_name'] ?? currentUser['sname'] ?? '').toString();
    final String aridNumber = (currentUser['roll_number'] ?? '').toString();

    final String initials = studentName
        .split(' ')
        .where((s) => s.isNotEmpty)
        .map((s) => s[0].toUpperCase())
        .take(2)
        .join();

    // Academic week computed directly from active `sessions.start_date` & `end_date`
    final String? startStr = _activeSession?['start_date']?.toString();
    final String? endStr = _activeSession?['end_date']?.toString();
    final String sessionName = (_activeSession?['session_name'] ?? '')
        .toString();

    String weekLabel = 'No active session';
    if (startStr != null && endStr != null) {
      final start = DateTime.tryParse(startStr);
      final end = DateTime.tryParse(endStr);
      if (start != null && end != null) {
        final totalWeeks = ((end.difference(start).inDays) / 7).ceil().clamp(
          1,
          52,
        );
        final elapsedWeeks =
            ((DateTime.now().difference(start).inDays) ~/ 7 + 1).clamp(
              1,
              totalWeeks,
            );
        weekLabel = 'Week $elapsedWeeks of $totalWeeks';
      }
    }

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppColors.background,
      drawer: StudentDrawer(
        studentName: studentName,
        aridNumber: aridNumber,
        enrolledCourses: _enrolledCourses,
        isLoadingCourses: _isLoadingDashboard,
        coursesErrorMessage: _dashboardErrorMessage,
        onRetryCourses: _fetchDashboardData,
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _fetchDashboardData,
          color: AppColors.primary,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.screenPadding,
              vertical: 12,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Top Header (Menu + Avatar + Greeting + Notifications)
                Row(
                  children: [
                    InkWell(
                      onTap: () => _scaffoldKey.currentState?.openDrawer(),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Icon(
                          Icons.menu_rounded,
                          color: AppColors.textPrimary,
                          size: 22,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: AppColors.primaryLight,
                      child: Text(
                        initials.isNotEmpty ? initials : '?',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            studentName.isNotEmpty
                                ? 'Welcome, ${studentName.split(' ').first}'
                                : 'Welcome',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              color: AppColors.textMuted,
                            ),
                          ),
                          Text(
                            aridNumber.isNotEmpty
                                ? aridNumber
                                : 'Ready to make progress?',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        Navigator.pushNamed(
                          context,
                          AppRoutes.studentNotifications,
                        );
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Icon(
                          Icons.notifications_none_rounded,
                          color: AppColors.textPrimary,
                          size: 22,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // 2. Global Search Bar
                InkWell(
                  onTap: () {
                    Navigator.pushNamed(context, AppRoutes.studentSearch);
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.search, color: AppColors.primary, size: 22),
                        SizedBox(width: 10),
                        Text(
                          'Search courses, materials, and topics',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.textMuted,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                if (_isLoadingDashboard)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: AppColors.primary,
                      ),
                    ),
                  )
                else if (_dashboardErrorMessage != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: Color(0xFFDC2626),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _dashboardErrorMessage!,
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFFDC2626),
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _fetchDashboardData,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  )
                else ...[
                  // 3. Academic Week Banner (from `sessions` table)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'ACADEMIC WEEK',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              weekLabel,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        if (sessionName.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primaryLight,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              sessionName,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Continue Learning Hero Card:
                  InkWell(
                    onTap: () async {
                      final material = _lastOpenedMaterial;
                      if (material == null) {
                        await Navigator.pushNamed(
                          context,
                          AppRoutes.studentMaterials,
                        );
                      } else {
                        await Navigator.pushNamed(
                          context,
                          AppRoutes.studentNotesViewer,
                          arguments: material,
                        );
                      }
                      if (mounted) await _fetchDashboardData();
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppColors.heroCardBg,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primaryDark.withOpacity(0.2),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: _lastOpenedMaterial == null
                          ? const Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'CONTINUE LEARNING',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.5,
                                    color: Colors.white70,
                                  ),
                                ),
                                SizedBox(height: 8),
                                Text(
                                  'Open a learning material and it will appear here for quick access.',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: const Text(
                                        'CONTINUE LEARNING',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.5,
                                          color: Color(0xFF0284C7),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  (_lastOpenedMaterial!['title'] ??
                                          'Untitled material')
                                      .toString(),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  [
                                        _lastOpenedMaterial!['course_code'],
                                        (_lastOpenedMaterial!['file_type'] ??
                                                'File')
                                            .toString()
                                            .toUpperCase(),
                                      ]
                                      .where(
                                        (part) => part != null && part != '',
                                      )
                                      .join(' · '),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w400,
                                    color: Colors.white.withOpacity(0.8),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 5. Four Quick Action Cards
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildQuickAction(
                        icon: Icons.cloud_upload_outlined,
                        label: 'Upload',
                        color: const Color(0xFFE0F2FE),
                        iconColor: const Color(0xFF0284C7),
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.studentUploadMaterial,
                        ),
                      ),
                      _buildQuickAction(
                        icon: Icons.notes_rounded,
                        label: 'Summary',
                        color: const Color(0xFFE0F7F6),
                        iconColor: const Color(0xFF0D9488),
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.studentSummaryConfig,
                        ),
                      ),
                      _buildQuickAction(
                        icon: Icons.help_outline_rounded,
                        label: 'Quiz',
                        color: const Color(0xFFFEF3C7),
                        iconColor: const Color(0xFFD97706),
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.studentQuizConfig,
                        ),
                      ),
                      _buildQuickAction(
                        icon: Icons.layers_outlined,
                        label: 'Flashcards',
                        color: const Color(0xFFF3E8FF),
                        iconColor: const Color(0xFF9333EA),
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.studentFlashcardConfig,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // 6. Live Study Time & Streak Card + Quiz Avg Metric
                  StudyTimeCard(timerService: StudyTimerService.instance),
                  const SizedBox(height: 18),

                  // 7. Recent Materials Card (from `materials` table)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Recent materials',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            InkWell(
                              onTap: () {
                                Navigator.pushNamed(
                                  context,
                                  AppRoutes.studentMaterials,
                                );
                              },
                              child: const Text(
                                'View all',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (_recentMaterials.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'No materials available for your enrolled courses yet.',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.textMuted,
                              ),
                            ),
                          )
                        else
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _recentMaterials.length,
                            separatorBuilder: (_, _) => const Divider(
                              height: 20,
                              color: AppColors.borderLight,
                            ),
                            itemBuilder: (context, index) {
                              final mat = _recentMaterials[index];
                              final String fileType =
                                  (mat['file_type'] ?? 'pdf')
                                      .toString()
                                      .toLowerCase();
                              final int? pages = (mat['total_pages'] as num?)
                                  ?.toInt();
                              final String relTime = _formatRelativeDate(
                                mat['upload_date']?.toString(),
                              );

                              final List<String> metaParts = [
                                fileType.toUpperCase(),
                                if (pages != null) '$pages pages',
                                if (relTime.isNotEmpty) relTime,
                              ];

                              return _buildMaterialRow(
                                icon: fileType == 'audio'
                                    ? Icons.graphic_eq_rounded
                                    : fileType == 'image'
                                    ? Icons.image_outlined
                                    : Icons.description_outlined,
                                iconBg: fileType == 'audio'
                                    ? const Color(0xFFE0F2FE)
                                    : AppColors.primaryLight,
                                iconColor: fileType == 'audio'
                                    ? const Color(0xFF0284C7)
                                    : AppColors.primary,
                                title: (mat['title'] ?? 'Untitled').toString(),
                                subtitle: metaParts.join(' · '),
                                onTap: () => Navigator.pushNamed(
                                  context,
                                  AppRoutes.studentNotesViewer,
                                  arguments: mat,
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: StudentBottomNav(
        currentIndex: _currentNavIndex,
        onTap: _onBottomNavTap,
      ),
    );
  }

  Widget _buildQuickAction({
    required IconData icon,
    required String label,
    required Color color,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: iconColor, size: 24),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMaterialRow({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.more_horiz_rounded,
            color: AppColors.textMuted,
            size: 20,
          ),
        ],
      ),
    );
  }
}
