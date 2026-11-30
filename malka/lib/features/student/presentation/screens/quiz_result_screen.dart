import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/navigation/app_routes.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/error_mapper.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../core/widgets/primary_button.dart';

class QuizResultScreen extends StatefulWidget {
  final int score;
  final int total;
  final Map<String, dynamic>? quizConfig;

  const QuizResultScreen({
    super.key,
    this.score = 0,
    this.total = 0,
    this.quizConfig,
  });

  @override
  State<QuizResultScreen> createState() => _QuizResultScreenState();
}

class _QuizResultScreenState extends State<QuizResultScreen> {
  bool _isGeneratingNew = false;

  Future<void> _generateNewQuiz() async {
    final config = widget.quizConfig ?? const <String, dynamic>{};
    final materialId = (config['material_id'] as num?)?.toInt();
    if (materialId == null) {
      SnackbarHelper.showError(
        context,
        'The original material is unavailable.',
      );
      return;
    }
    setState(() => _isGeneratingNew = true);
    try {
      final quiz = await ApiService.generateQuiz(
        materialId: materialId,
        title: config['title']?.toString() ?? 'Practice Quiz',
        numQuestions:
            (config['num_questions'] as num?)?.toInt() ?? widget.total,
        quizType: config['quiz_type']?.toString() ?? 'mcq',
        difficultyLevel: config['difficulty_level']?.toString() ?? 'Easy',
        forceRegenerate: true,
      );
      if (!mounted) return;
      Navigator.pushReplacementNamed(
        context,
        AppRoutes.studentQuizQuestion,
        arguments: <String, dynamic>{
          ...quiz,
          'course_code': config['course_code']?.toString() ?? '',
          'material_id': materialId,
        },
      );
    } catch (error) {
      if (mounted) {
        SnackbarHelper.showError(context, ErrorMapper.toUserMessage(error));
      }
    } finally {
      if (mounted) setState(() => _isGeneratingNew = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final score = widget.score;
    final total = widget.total;
    final double pct = total > 0 ? score / total : 0;
    final String grade = pct >= 0.8
        ? 'Excellent'
        : pct >= 0.6
        ? 'Good'
        : 'Needs Revision';
    final Color gradeColor = pct >= 0.8
        ? AppColors.success
        : pct >= 0.6
        ? AppColors.warning
        : AppColors.error;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppConstants.screenPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Score card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.heroCardBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    const Text(
                      'Quiz Complete',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '$score/$total',
                      style: const TextStyle(
                        fontSize: 56,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: gradeColor.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        grade,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: gradeColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Progress arc (simple linear for now)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: pct,
                        minHeight: 8,
                        backgroundColor: Colors.white24,
                        valueColor: AlwaysStoppedAnimation<Color>(gradeColor),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${(pct * 100).toStringAsFixed(0)}% score',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white60,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Submitted answer totals
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      label: 'Correct',
                      value: '$score',
                      color: AppColors.success,
                      icon: Icons.check_circle_outline_rounded,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StatCard(
                      label: 'Wrong',
                      value: '${total - score}',
                      color: AppColors.error,
                      icon: Icons.cancel_outlined,
                    ),
                  ),
                ],
              ),
              const Spacer(),

              // CTA buttons
              PrimaryButton(
                text: 'Generate New',
                icon: Icons.refresh,
                isLoading: _isGeneratingNew,
                onPressed: _generateNewQuiz,
              ),
              const SizedBox(height: 10),
              PrimaryButton(
                text: 'Start new quiz',
                icon: Icons.replay_rounded,
                onPressed: () => Navigator.pushReplacementNamed(
                  context,
                  AppRoutes.studentQuizConfig,
                ),
              ),
              const SizedBox(height: 10),
              PrimaryButton(
                text: 'Ask AI Tutor about weak topics',
                icon: Icons.psychology_outlined,
                isOutlined: true,
                onPressed: () => Navigator.pushReplacementNamed(
                  context,
                  AppRoutes.studentAiTutor,
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.pushReplacementNamed(
                    context,
                    AppRoutes.studentDashboard,
                  ),
                  child: const Text(
                    'Back to dashboard',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  const _StatCard({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}
