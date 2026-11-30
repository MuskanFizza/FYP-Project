import 'package:flutter/material.dart';
import 'package:malka/core/services/study_timer_service.dart';
import 'package:malka/core/data/user_session.dart';
import 'package:malka/features/student/presentation/screens/widgets/study_time_card.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/navigation/app_routes.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/student_bottom_nav_bar.dart';
import '../../../../core/utils/error_mapper.dart';

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  bool _isLoading = true;
  String? _errorMessage;

  // Dynamic header metadata (populated from sessions / students table)
  String _dateRangeLabel = '';
  String _semesterLabel = '';

  // Top KPI Metrics (0 / empty by default — zero dummy data)
  int _overallPercentage = 0;
  int _quizAverage = 0;
  String _studyDurationLabel = '—';
  String _streakDays = '—';

  // Chart series (7 items for M T W T F S S)
  String _weeklyStudyDelta = '';
  List<Map<String, dynamic>> _weeklyStudyBars = [];
  List<Map<String, dynamic>> _quizTrendBars = [];

  // Subject performance list (joined from enrollments -> courses -> student_progress)
  List<Map<String, dynamic>> _subjectPerformance = [];

  // Topic & revision history (joined from student_progress -> topics -> quiz_attempts)
  int _totalSessions = 0;
  List<Map<String, dynamic>> _topicHistory = [];

  @override
  void initState() {
    super.initState();
    _fetchStudentProgress();
  }

  /// Loads active app study time and quiz-attempt analytics separately.
  Future<void> _fetchStudentProgress() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final int? activeStudentId = UserSession.instance.userId;
    if (activeStudentId == null) {
      setState(() {
        _errorMessage = 'Student session is unavailable. Please sign in again.';
        _isLoading = false;
      });
      return;
    }

    try {
      final responses = await Future.wait([
        ApiService.getStudentStudyProgress(activeStudentId),
        ApiService.getStudentQuizProgress(activeStudentId),
      ]);
      if (!mounted) return;
      loadProgressFromJson(responses[0], responses[1]);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = ErrorMapper.toUserMessage(error);
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void loadProgressFromJson(
    Map<String, dynamic> studyData,
    Map<String, dynamic> quizData,
  ) {
    setState(() {
      final weeklySeconds =
          (studyData['weekly_study_seconds'] as num?)?.toInt() ?? 0;
      final hours = weeklySeconds ~/ 3600;
      final minutes = (weeklySeconds % 3600) ~/ 60;
      _studyDurationLabel = hours > 0 ? '${hours}h ${minutes}m' : '${minutes}m';
      _streakDays =
          '${(studyData['streak_days'] as num?)?.toInt() ?? StudyTimerService.instance.currentStreak}';
      final goalSeconds =
          ((studyData['goal_seconds'] ?? studyData['daily_goal_seconds'])
                  as num?)
              ?.toDouble() ??
          StudyTimerService.instance.goalSeconds.toDouble();
      _semesterLabel = '';
      _quizAverage = (quizData['average_score'] as num?)?.round() ?? 0;
      _overallPercentage = _quizAverage;
      _totalSessions = (quizData['total_quizzes'] as num?)?.round() ?? 0;
      _topicHistory = List<Map<String, dynamic>>.from(
        (quizData['recent_attempts'] as List? ?? const <dynamic>[]).map(
          (attempt) => Map<String, dynamic>.from(attempt as Map),
        ),
      );
      _quizTrendBars = _topicHistory.reversed
          .map(
            (attempt) => <String, dynamic>{
              'day': (attempt['attempted_at']?.toString() ?? '')
                  .split('T')
                  .first,
              'score': attempt['total_score'],
            },
          )
          .toList();
      final bars = studyData['daily_study_bars'] as List? ?? const <dynamic>[];
      _weeklyStudyBars = bars.map((item) {
        final bar = Map<String, dynamic>.from(item as Map);
        final seconds = (bar['active_seconds'] as num?)?.toDouble() ?? 0;
        return <String, dynamic>{
          'day': (bar['day']?.toString() ?? 'M').substring(0, 1),
          'value': goalSeconds <= 0
              ? 0.0
              : (seconds / goalSeconds).clamp(0.0, 1.0),
          'is_today': bar['goal_met'] == true,
        };
      }).toList();
      _subjectPerformance = [];
      _weeklyStudyDelta = '$hours h ${minutes} m this week';
    });
  }

  void _onBottomNavTap(int index) {
    if (index == 4) return;
    switch (index) {
      case 0:
        Navigator.pushReplacementNamed(context, AppRoutes.studentDashboard);
        break;
      case 1:
        Navigator.pushReplacementNamed(context, AppRoutes.studentMaterials);
        break;
      case 2:
        Navigator.pushReplacementNamed(context, AppRoutes.studentAiTutor);
        break;
      case 3:
        Navigator.pushReplacementNamed(context, AppRoutes.studentPractice);
        break;
    }
  }

  bool get _hasAnyData =>
      _overallPercentage > 0 ||
      _quizAverage > 0 ||
      _subjectPerformance.isNotEmpty ||
      _topicHistory.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _fetchStudentProgress,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppConstants.screenPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header ("Your progress" + Subtitle + Calendar Button)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Your progress',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            (_dateRangeLabel.isNotEmpty ||
                                    _semesterLabel.isNotEmpty)
                                ? '$_dateRangeLabel${_dateRangeLabel.isNotEmpty && _semesterLabel.isNotEmpty ? ' · ' : ''}$_semesterLabel'
                                : 'Synced with your enrolled courses',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'All-time',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 80),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: AppColors.primary,
                      ),
                    ),
                  )
                else if (_errorMessage != null)
                  _buildErrorCard()
                else ...[
                  // 1. Top Bento Grid (Overall Donut Card + Quiz Avg / Study / Streak)
                  _buildTopStatsGrid(),
                  const SizedBox(height: 14),

                  StudyTimeCard(timerService: StudyTimerService.instance),
                  const SizedBox(height: 14),

                  // 2. Two-Column Charts Row (Weekly study time + Quiz score trend)
                  Row(
                    children: [
                      Expanded(
                        child: _buildBarChartCard(
                          title: 'Weekly study time',
                          badgeText: _weeklyStudyDelta,
                          badgeBg: const Color(0xFFDCFCE7),
                          badgeColor: AppColors.success,
                          bars: _weeklyStudyBars,
                          defaultBarColor: const Color(0xFFBAE6FD),
                          highlightBarColor: const Color(0xFF0284C7),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildBarChartCard(
                          title: 'Quiz score trend',
                          badgeText: _quizAverage > 0 ? '$_quizAverage%' : '',
                          badgeBg: AppColors.primaryLight,
                          badgeColor: AppColors.primary,
                          bars: _quizTrendBars,
                          defaultBarColor: const Color(0xFFC7D2FE),
                          highlightBarColor: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 3. Subject Performance Card
                  _buildSubjectPerformanceCard(),
                  const SizedBox(height: 14),

                  // 4. Topic & Revision History Card
                  _buildTopicHistoryCard(),

                  if (!_hasAnyData) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: AppColors.primary,
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'No progress records yet. Complete a quiz or study session to populate your analytics from the database.',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                ],
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: StudentBottomNav(
        currentIndex: 4,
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
          const Icon(Icons.cloud_off_rounded, size: 36, color: AppColors.error),
          const SizedBox(height: 10),
          Text(
            _errorMessage ?? 'Unable to load progress data',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: _fetchStudentProgress,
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

  /// Top Bento Grid: Left Deep Indigo Overall Circular Ring + Right 3 Metric Cards
  Widget _buildTopStatsGrid() {
    final double overallRatio = (_overallPercentage.clamp(0, 100)) / 100.0;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Left Dark Indigo Overall Percentage Card
          Expanded(
            flex: 10,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF282673),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Center(
                child: SizedBox(
                  width: 96,
                  height: 96,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 96,
                        height: 96,
                        child: CircularProgressIndicator(
                          value: overallRatio,
                          strokeWidth: 9,
                          backgroundColor: Colors.white.withValues(alpha: 0.14),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFF0EA5E9),
                          ),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$_overallPercentage%',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const Text(
                            'QUIZ AVG',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.5,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Right Column: QUIZ AVG + STUDY row on top, STREAK card below
          Expanded(
            flex: 15,
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _buildMiniMetricCard(
                        label: 'QUIZ AVG',
                        value: '$_quizAverage%',
                        icon: Icons.emoji_events_outlined,
                        iconColor: AppColors.success,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildMiniMetricCard(
                        label: 'STUDY',
                        value: _studyDurationLabel,
                        icon: Icons.access_time_rounded,
                        iconColor: const Color(0xFF0284C7),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildMiniMetricCard(
                  label: 'STREAK',
                  value: _streakDays,
                  icon: Icons.local_fire_department_outlined,
                  iconColor: AppColors.primary,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniMetricCard({
    required String label,
    required String value,
    required IconData icon,
    required Color iconColor,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                  color: AppColors.textMuted,
                ),
              ),
              Icon(icon, size: 17, color: iconColor),
            ],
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

  /// Weekly Study Time & Quiz Score Trend Bar Chart Card
  Widget _buildBarChartCard({
    required String title,
    required String badgeText,
    required Color badgeBg,
    required Color badgeColor,
    required List<Map<String, dynamic>> bars,
    required Color defaultBarColor,
    required Color highlightBarColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (badgeText.isNotEmpty) ...[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: badgeColor,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          if (bars.isEmpty)
            const Text(
              'No trend data available.',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            )
          else
            SizedBox(
              height: 88,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: bars.map((bar) {
                  final String day = bar['day'] as String? ?? '';
                  final double rawVal = bar.containsKey('value')
                      ? (bar['value'] as num?)?.toDouble() ?? 0.08
                      : (((bar['score'] as num?)?.toDouble() ?? 8.0) / 100.0);
                  final double clampedRatio = rawVal.clamp(0.08, 1.0);
                  final bool isHighlight = bar['is_today'] == true;

                  return Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        width: 11,
                        height: 66 * clampedRatio,
                        decoration: BoxDecoration(
                          color: isHighlight
                              ? highlightBarColor
                              : defaultBarColor,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        day,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 10,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }

  /// Subject Performance Horizontal Progress Bars Card
  Widget _buildSubjectPerformanceCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Subject performance',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              GestureDetector(
                onTap: () =>
                    Navigator.pushNamed(context, AppRoutes.studentMaterials),
                child: const Text(
                  'See all',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_subjectPerformance.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No enrolled subject scores recorded yet.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  color: AppColors.textMuted,
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _subjectPerformance.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (context, index) {
                final subj = _subjectPerformance[index];
                final String name = subj['course_name'] as String? ?? '';
                final int pct = ((subj['percentage'] as num?)?.round() ?? 0)
                    .clamp(0, 100);

                // Strong (>=75%) green, moderate (65-74%) primary indigo, weak (<65%) amber
                final Color barColor = pct >= 75
                    ? AppColors.success
                    : (pct >= 65 ? AppColors.primary : const Color(0xFFB45309));

                return Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 6,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: pct / 100.0,
                          minHeight: 7,
                          backgroundColor: const Color(0xFFE2E8F0),
                          valueColor: AlwaysStoppedAnimation<Color>(barColor),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 34,
                      child: Text(
                        '$pct%',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: barColor,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  /// Topic & Revision History Card (Needs Revision vs Mastered)
  Widget _buildTopicHistoryCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Recent quiz attempts',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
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
                  '$_totalSessions QUIZZES',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_topicHistory.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No quiz attempts recorded yet.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  color: AppColors.textMuted,
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _topicHistory.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (context, index) {
                final item = _topicHistory[index];
                return Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        Icons.quiz_outlined,
                        size: 20,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item['title']?.toString() ?? 'Quiz',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${item['total_score'] ?? 0}% · ${item['attempted_at'] ?? ''}',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}
