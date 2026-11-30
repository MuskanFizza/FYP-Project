import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/data/user_session.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/navigation/app_routes.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/error_mapper.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../core/widgets/primary_button.dart';

class QuizQuestionScreen extends StatefulWidget {
  final Map<String, dynamic>? quizData;

  const QuizQuestionScreen({super.key, this.quizData});

  @override
  State<QuizQuestionScreen> createState() => _QuizQuestionScreenState();
}

class _QuizQuestionScreenState extends State<QuizQuestionScreen> {
  int _currentQ = 0;
  int? _selectedAnswerId;
  bool _answered = false;
  bool _isSubmitting = false;
  int _timeLeft = 30;
  Timer? _timer;
  final Stopwatch _quizStopwatch = Stopwatch();
  late final List<Map<String, dynamic>> _questions;
  final List<Map<String, dynamic>> _answers = [];

  @override
  void initState() {
    super.initState();
    _questions = List<Map<String, dynamic>>.from(
      (widget.quizData?['questions'] as List? ?? const <dynamic>[]).map(
        (question) => Map<String, dynamic>.from(question as Map),
      ),
    );
    if (_questions.isNotEmpty) {
      _quizStopwatch.start();
      _startTimer();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timeLeft = 30;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_timeLeft > 0) {
        setState(() => _timeLeft--);
      } else {
        t.cancel();
        _submitAnswer(null);
      }
    });
  }

  void _submitAnswer(int? index) {
    if (_answered) return;
    _timer?.cancel();
    setState(() {
      _answered = true;
      if (index != null) {
        final question = _questions[_currentQ];
        final options = List<Map<String, dynamic>>.from(
          (question['options'] as List).map(
            (option) => Map<String, dynamic>.from(option as Map),
          ),
        );
        _selectedAnswerId = (options[index]['option_id'] as num?)?.toInt();
        _answers.add(<String, dynamic>{
          'question_id': question['question_id'],
          'selected_option_id': _selectedAnswerId,
        });
      } else {
        _selectedAnswerId = null;
      }
    });
  }

  Future<void> _nextQuestion() async {
    if (_currentQ < _questions.length - 1) {
      setState(() {
        _currentQ++;
        _selectedAnswerId = null;
        _answered = false;
      });
      _startTimer();
    } else {
      final int? studentId = UserSession.instance.userId;
      final int? quizId = (widget.quizData?['quiz_id'] as num?)?.toInt();
      if (studentId == null || quizId == null) {
        SnackbarHelper.showError(context, 'Quiz session is unavailable.');
        return;
      }
      setState(() => _isSubmitting = true);
      try {
        final result = await ApiService.submitQuiz(
          studentId: studentId,
          quizId: quizId,
          answers: _answers,
          timeTakenSeconds: _quizStopwatch.elapsed.inSeconds,
        );
        if (!mounted) return;
        Navigator.pushReplacementNamed(
          context,
          AppRoutes.studentQuizResult,
          arguments: <String, dynamic>{
            'score': (result['correct'] as num?)?.toInt() ?? 0,
            'total': (result['total'] as num?)?.toInt() ?? 0,
            'score_percentage': result['score_percentage'],
            'quiz_config': <String, dynamic>{
              'material_id': widget.quizData?['material_id'],
              'course_code': widget.quizData?['course_code'],
              'title': widget.quizData?['title'],
              'num_questions': _questions.length,
              'quiz_type': widget.quizData?['quiz_type'],
              'difficulty_level': widget.quizData?['difficulty_level'],
            },
          },
        );
      } catch (error) {
        if (mounted) {
          SnackbarHelper.showError(context, ErrorMapper.toUserMessage(error));
        }
      } finally {
        if (mounted) setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _quizStopwatch.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_questions.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('No quiz questions were provided.')),
      );
    }
    final Map<String, dynamic> q = _questions[_currentQ];
    final List<Map<String, dynamic>> options = List<Map<String, dynamic>>.from(
      (q['options'] as List).map(
        (option) => Map<String, dynamic>.from(option as Map),
      ),
    );
    final String courseCode = widget.quizData?['course_code']?.toString() ?? '';
    final progress = (_currentQ + 1) / _questions.length;
    final timerColor = _timeLeft <= 10 ? AppColors.error : AppColors.primary;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.screenPadding,
            vertical: 12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row: Back + Progress + Timer
              Row(
                children: [
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: const Icon(
                        Icons.close,
                        color: AppColors.textPrimary,
                        size: 18,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Q${_currentQ + 1} of ${_questions.length}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 5,
                            backgroundColor: AppColors.border,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: timerColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.access_time_rounded,
                          color: timerColor,
                          size: 14,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          Formatters.formatTimer(_timeLeft),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: timerColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Question card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.heroCardBg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        courseCode,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.aiCyan,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      q['question_text']?.toString() ?? '',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Answer options
              ...List.generate(options.length, (i) {
                Color bg = AppColors.surface;
                Color border = AppColors.border;
                Color textColor = AppColors.textPrimary;
                IconData? trailingIcon;

                if (_selectedAnswerId == options[i]['option_id']) {
                  bg = AppColors.primaryLight;
                  border = AppColors.primary;
                  textColor = AppColors.primary;
                  trailingIcon = Icons.check_circle_outline_rounded;
                }

                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GestureDetector(
                    onTap: _answered ? null : () => _submitAnswer(i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: border),
                      ),
                      child: Row(
                        children: [
                          Text(
                            String.fromCharCode(65 + i), // A, B, C, D
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: textColor,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              options[i]['option_text']?.toString() ?? '',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: textColor,
                              ),
                            ),
                          ),
                          if (trailingIcon != null)
                            Icon(trailingIcon, color: textColor, size: 18),
                        ],
                      ),
                    ),
                  ),
                );
              }),

              if (_answered) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.lightbulb_outline_rounded,
                        color: AppColors.primary,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _selectedAnswerId == null
                              ? 'Time expired. No answer was recorded.'
                              : 'Answer recorded.',
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              const Spacer(),

              if (_answered)
                PrimaryButton(
                  text: _isSubmitting
                      ? 'Submitting...'
                      : _currentQ < _questions.length - 1
                      ? 'Next question'
                      : 'See results',
                  icon: Icons.arrow_forward_rounded,
                  iconAfterText: true,
                  onPressed: _isSubmitting ? () {} : _nextQuestion,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
