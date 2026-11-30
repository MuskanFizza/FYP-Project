import 'package:flutter/material.dart';
import 'package:malka/core/data/user_session.dart';
import 'package:malka/core/constants/app_constants.dart';
import 'package:malka/core/navigation/app_routes.dart';
import 'package:malka/core/services/api_service.dart';
import 'package:malka/core/theme/app_colors.dart';
import 'package:malka/core/widgets/custom_top_app_bar.dart';
import 'package:malka/core/widgets/student_bottom_nav_bar.dart';
import 'package:malka/core/utils/error_mapper.dart';

class PracticeToolsScreen extends StatefulWidget {
  const PracticeToolsScreen({super.key});

  @override
  State<PracticeToolsScreen> createState() => _PracticeToolsScreenState();
}

class _PracticeToolsScreenState extends State<PracticeToolsScreen> {
  // Dynamic Generate Options list
  final List<Map<String, dynamic>> _generateOptions = [
    {
      'title': 'Generate Summary',
      'subtitle': 'Turn notes into clear key takeaways.',
      'icon': Icons.description_outlined,
      'route': AppRoutes.studentSummaryConfig,
    },
    {
      'title': 'Generate Quiz',
      'subtitle': 'Test understanding with practice questions.',
      'icon': Icons.checklist_rounded,
      'route': AppRoutes.studentQuizConfig,
    },
    {
      'title': 'Generate Flashcards',
      'subtitle': 'Remember key concepts with quick revision cards.',
      'icon': Icons.layers_outlined,
      'route': AppRoutes.studentFlashcardConfig,
    },
  ];

  List<Map<String, dynamic>> _historyItems = [];
  bool _isLoadingHistory = true;
  String? _historyError;

  @override
  void initState() {
    super.initState();
    _loadPracticeHistory();
  }

  Future<void> _loadPracticeHistory() async {
    final userId = UserSession.instance.userId;
    if (userId == null) {
      setState(() {
        _historyError = ErrorMapper.authenticationMessage;
        _isLoadingHistory = false;
      });
      return;
    }
    setState(() {
      _isLoadingHistory = true;
      _historyError = null;
    });
    try {
      final response = await ApiService.getStudentPracticeHistory(userId);
      final history = List<Map<String, dynamic>>.from(
        (response['history'] as List?) ?? const [],
      );
      if (!mounted) return;
      setState(() {
        _historyItems = history;
        _isLoadingHistory = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _historyError = ErrorMapper.toUserMessage(error);
        _isLoadingHistory = false;
      });
    }
  }

  void _onBottomNavTap(int index) {
    if (index == 3) return;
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
      case 4:
        Navigator.pushReplacementNamed(context, AppRoutes.studentProgress);
        break;
    }
  }

  void _openHistoryItem(Map<String, dynamic> item) {
    final String type = item['type'] as String? ?? 'summary';
    if (type == 'quiz') {
      Navigator.pushNamed(context, AppRoutes.studentQuizConfig);
    } else {
      Navigator.pushNamed(
        context,
        AppRoutes.studentSummaryResult,
        arguments: item,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const CustomTopBar(title: 'Practice Tools'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.screenPadding,
            vertical: AppConstants.spacingMd,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Section 1: Generate
              const Text(
                'Generate',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Create new summaries and quizzes from your notes.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppConstants.spacingMd),

              ..._generateOptions.map((option) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _buildPracticeCard(
                    icon: option['icon'] as IconData,
                    title: option['title'] as String,
                    subtitleWidget: Text(
                      option['subtitle'] as String,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: AppColors.textMuted,
                      ),
                    ),
                    onTap: () {
                      Navigator.pushNamed(context, option['route'] as String);
                    },
                  ),
                );
              }),

              const SizedBox(height: AppConstants.spacingMd),

              // Section 2: History
              const Text(
                'History',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Saved summaries and quizzes from your materials.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppConstants.spacingMd),

              if (_isLoadingHistory)
                const Center(child: CircularProgressIndicator())
              else if (_historyError != null)
                Column(
                  children: [
                    Text(_historyError!, textAlign: TextAlign.center),
                    TextButton(
                      onPressed: _loadPracticeHistory,
                      child: const Text('Retry'),
                    ),
                  ],
                )
              else if (_historyItems.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(
                      AppConstants.cardRadius,
                    ),
                    border: Border.all(color: AppColors.border, width: 1),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'No saved summaries or quizzes yet.',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          color: AppColors.textMuted,
                        ),
                      ),
                      TextButton(
                        onPressed: _loadPracticeHistory,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _historyItems.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final item = _historyItems[index];
                    final bool isQuiz = item['type'] == 'quiz';
                    final String? scoreText = item['score_text'] as String?;

                    return _buildPracticeCard(
                      icon: isQuiz
                          ? Icons.checklist_rounded
                          : Icons.description_outlined,
                      title: item['title'] as String? ?? 'Untitled',
                      titleColor: AppColors.textPrimary,
                      subtitleWidget: Row(
                        children: [
                          Text(
                            item['subtitle'] as String? ?? '',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              color: AppColors.textMuted,
                            ),
                          ),
                          if (isQuiz && scoreText != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight,
                                borderRadius: BorderRadius.circular(
                                  AppConstants.pillRadius,
                                ),
                              ),
                              child: Text(
                                scoreText,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      onTap: () => _openHistoryItem(item),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: StudentBottomNav(
        currentIndex: 3,
        onTap: _onBottomNavTap,
      ),
    );
  }

  Widget _buildPracticeCard({
    required IconData icon,
    required String title,
    Color titleColor = AppColors.primary,
    required Widget subtitleWidget,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppConstants.cardRadius),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppConstants.cardRadius),
          border: Border.all(color: AppColors.border, width: 1),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(AppConstants.cardRadius),
              ),
              child: Icon(icon, color: AppColors.primary, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 3),
                  subtitleWidget,
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.primary,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}
