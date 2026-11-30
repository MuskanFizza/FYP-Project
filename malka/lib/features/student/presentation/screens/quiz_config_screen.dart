import 'package:flutter/material.dart';

import '../../../../core/data/user_session.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/navigation/app_routes.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/custom_top_app_bar.dart';
import '../../../../core/widgets/primary_button.dart';
import '../../../../core/widgets/student_bottom_nav_bar.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../core/utils/error_mapper.dart';

class QuizConfigScreen extends StatefulWidget {
  const QuizConfigScreen({super.key});

  @override
  State<QuizConfigScreen> createState() => _QuizConfigScreenState();
}

class _QuizConfigScreenState extends State<QuizConfigScreen> {
  String _selectedQuizType = 'mcq';
  int _questionCount = 10;
  String _difficulty = 'Easy';
  List<Map<String, dynamic>> _materials = [];
  Map<String, dynamic>? _selectedMaterial;
  bool _isLoading = true;
  bool _isGenerating = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMaterials();
  }

  Future<void> _loadMaterials() async {
    final int? studentId = UserSession.instance.userId;
    if (studentId == null) {
      setState(() {
        _error = 'Student session is unavailable. Please sign in again.';
        _isLoading = false;
      });
      return;
    }
    try {
      final materials = await ApiService.getStudentMaterials(studentId);
      if (!mounted) return;
      setState(() {
        _materials = materials;
        _selectedMaterial = materials.isEmpty ? null : materials.first;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = ErrorMapper.toUserMessage(error);
        _isLoading = false;
      });
    }
  }

  Future<void> _startQuiz() async {
    final material = _selectedMaterial;
    if (material == null) {
      SnackbarHelper.showError(context, 'Select a material first.');
      return;
    }
    setState(() => _isGenerating = true);
    try {
      final materialId = (material['material_id'] as num).toInt();
      final savedQuizzes = await ApiService.getMaterialQuizzes(materialId);
      final matchingQuizzes = savedQuizzes.cast<Map<String, dynamic>>().where(
        (item) =>
            item['quiz_type']?.toString().toLowerCase() ==
                _selectedQuizType.toLowerCase() &&
            item['difficulty_level']?.toString().toLowerCase() ==
                _difficulty.toLowerCase() &&
            item['questions'] is List &&
            (item['questions'] as List).isNotEmpty,
      );
      final quiz = matchingQuizzes.isNotEmpty
          ? matchingQuizzes.first
          : await ApiService.generateQuiz(
              materialId: materialId,
              title:
                  '${material['course_code']?.toString() ?? ''} Practice Quiz',
              numQuestions: _questionCount,
              quizType: _selectedQuizType,
              difficultyLevel: _difficulty,
            );
      if (!mounted) return;
      Navigator.pushNamed(
        context,
        AppRoutes.studentQuizQuestion,
        arguments: <String, dynamic>{
          ...quiz,
          'material_id': materialId,
          'course_code': material['course_code'],
        },
      );
    } catch (error) {
      if (mounted) {
        SnackbarHelper.showError(context, ErrorMapper.toUserMessage(error));
      }
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const CustomTopBar(title: 'Create a quiz', showBackButton: false),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!),
                  TextButton(
                    onPressed: _loadMaterials,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            )
          : _materials.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('No study materials available yet.'),
                  TextButton(
                    onPressed: _loadMaterials,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(AppConstants.screenPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Material selector
                  const Text(
                    'Learning material',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<int>(
                        value: (_selectedMaterial?['material_id'] as num?)
                            ?.toInt(),
                        isExpanded: true,
                        icon: const Icon(
                          Icons.keyboard_arrow_down,
                          color: AppColors.textMuted,
                        ),
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textPrimary,
                        ),
                        items: _materials
                            .map(
                              (material) => DropdownMenuItem<int>(
                                value: (material['material_id'] as num?)
                                    ?.toInt(),
                                child: Text(
                                  '${material['course_code']?.toString() ?? ''} · ${material['title']?.toString() ?? ''}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (id) {
                          if (id == null) return;
                          setState(() {
                            _selectedMaterial = _materials.firstWhere(
                              (material) => material['material_id'] == id,
                            );
                          });
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Quiz type (MCQ or True/False only)
                  const Text(
                    'Quiz type',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _QuizTypeCard(
                        icon: Icons.check_circle_outline,
                        label: 'MCQ',
                        subtitle: 'Four choices',
                        selected: _selectedQuizType == 'mcq',
                        onTap: () => setState(() => _selectedQuizType = 'mcq'),
                      ),
                      const SizedBox(width: 10),
                      _QuizTypeCard(
                        icon: Icons.toggle_on_outlined,
                        label: 'True/False',
                        subtitle: 'Two choices',
                        selected: _selectedQuizType == 'true_false',
                        onTap: () =>
                            setState(() => _selectedQuizType = 'true_false'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Number of questions
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Number of questions',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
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
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$_questionCount Qs',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: _questionCount.toDouble(),
                    min: 5,
                    max: 30,
                    divisions: 25,
                    activeColor: AppColors.primary,
                    inactiveColor: AppColors.border,
                    onChanged: (v) =>
                        setState(() => _questionCount = v.round()),
                  ),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '5',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                      Text(
                        '30',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Difficulty
                  const Text(
                    'Difficulty',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: ['Easy', 'Hard'].map((d) {
                      final selected = _difficulty == d;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: d == 'Easy' ? 8 : 0),
                          child: GestureDetector(
                            onTap: () => setState(() => _difficulty = d),
                            child: Container(
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? AppColors.primary
                                    : AppColors.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selected
                                      ? AppColors.primary
                                      : AppColors.border,
                                ),
                              ),
                              child: Text(
                                d,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: selected
                                      ? Colors.white
                                      : AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 28),

                  PrimaryButton(
                    text: _isGenerating ? 'Preparing quiz...' : 'Start quiz',
                    icon: Icons.arrow_forward_rounded,
                    iconAfterText: true,
                    onPressed: _isGenerating ? () {} : _startQuiz,
                  ),
                ],
              ),
            ),
      bottomNavigationBar: StudentBottomNav(
        currentIndex: 3,
        onTap: (i) {
          if (i == 0) {
            Navigator.pushReplacementNamed(context, AppRoutes.studentDashboard);
          } else if (i == 1) {
            Navigator.pushReplacementNamed(context, AppRoutes.studentMaterials);
          } else if (i == 2) {
            Navigator.pushReplacementNamed(context, AppRoutes.studentAiTutor);
          } else if (i == 4) {
            Navigator.pushReplacementNamed(context, AppRoutes.studentProgress);
          }
        },
      ),
    );
  }
}

class _QuizTypeCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _QuizTypeCard({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.border,
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                color: selected ? Colors.white : AppColors.textMuted,
                size: 22,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10,
                  color: selected ? Colors.white70 : AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
