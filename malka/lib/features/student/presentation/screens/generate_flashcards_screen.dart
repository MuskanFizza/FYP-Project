import 'package:flutter/material.dart';

import '../../../../core/data/user_session.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/navigation/app_routes.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../core/utils/error_mapper.dart';
import '../../../../core/widgets/custom_top_app_bar.dart';
import '../../../../core/widgets/student_bottom_nav_bar.dart';

class GenerateFlashcardsScreen extends StatefulWidget {
  const GenerateFlashcardsScreen({super.key});

  @override
  State<GenerateFlashcardsScreen> createState() =>
      _GenerateFlashcardsScreenState();
}

class _GenerateFlashcardsScreenState extends State<GenerateFlashcardsScreen> {
  double _cardCount = 7;

  final List<Map<String, dynamic>> _categories = [
    {'label': 'Core concepts and definitions', 'checked': true},
    {'label': 'Formulas and notation', 'checked': true},
    {'label': 'Important examples', 'checked': true},
    {'label': 'Exam-focused facts', 'checked': true},
    {'label': 'Diagrams and processes', 'checked': false},
  ];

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

  Future<void> _onGenerateFlashcards() async {
    final List<String> selectedCategories = _categories
        .where((c) => c['checked'] == true)
        .map((c) => c['label'] as String)
        .toList();

    if (selectedCategories.isEmpty) {
      SnackbarHelper.showError(
        context,
        'Please select at least one category to generate flashcards',
      );
      return;
    }

    final material = _selectedMaterial;
    if (material == null) {
      SnackbarHelper.showError(context, 'Select a material first.');
      return;
    }
    setState(() => _isGenerating = true);
    try {
      final materialId = (material['material_id'] as num).toInt();
      final savedFlashcards = await ApiService.getMaterialFlashcards(
        materialId,
      );
      final availableCards = savedFlashcards
          .where((card) => selectedCategories.contains(card['category']))
          .map(
            (card) => <String, dynamic>{
              ...card,
              'front': card['text_statement'],
              'back': card['answer'],
            },
          )
          .toList();
      final flashcards = availableCards.isNotEmpty
          ? availableCards.take(_cardCount.round()).toList()
          : await ApiService.generateFlashcards(
              materialId: materialId,
              count: _cardCount.round(),
              categories: selectedCategories,
            );
      if (!mounted) return;
      if (flashcards.isEmpty) {
        SnackbarHelper.showError(
          context,
          'No flashcards were generated for this material.',
        );
        return;
      }
      Navigator.pushNamed(
        context,
        AppRoutes.studentFlashcardStudy,
        arguments: <String, dynamic>{
          'material_id': material['material_id'],
          'allocation_id': material['allocation_id'],
          'course_code': material['course_code'],
          'title': material['title'],
          'card_count': flashcards.length,
          'categories': selectedCategories,
          'flashcards': flashcards,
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

  @override
  Widget build(BuildContext context) {
    final int count = _cardCount.round();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const CustomTopBar(title: 'Generate flashcards'),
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
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppConstants.screenPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 2,
                      ),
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
                          dropdownColor: AppColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.textPrimary,
                          ),
                          items: _materials.map((material) {
                            return DropdownMenuItem<int>(
                              value: (material['material_id'] as num?)?.toInt(),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.description_outlined,
                                    color: AppColors.primary,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      material['title']?.toString() ?? '',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                          onChanged: (selectedId) {
                            if (selectedId == null) return;
                            setState(() {
                              _selectedMaterial = _materials.firstWhere(
                                (m) => m['material_id'] == selectedId,
                              );
                            });
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Include categories',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: List.generate(_categories.length, (i) {
                          final item = _categories[i];
                          return CheckboxListTile(
                            value: item['checked'] as bool,
                            activeColor: AppColors.primary,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(
                              item['label'] as String,
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            onChanged: (val) {
                              setState(
                                () => _categories[i]['checked'] = val ?? false,
                              );
                            },
                          );
                        }),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Number of cards',
                          style: TextStyle(
                            fontSize: 14,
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
                            '$count CARDS',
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
                      value: _cardCount,
                      min: 5,
                      max: 20,
                      divisions: 15,
                      activeColor: AppColors.primary,
                      inactiveColor: AppColors.border,
                      onChanged: (val) => setState(() => _cardCount = val),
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
                          '20',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed: _isGenerating ? null : _onGenerateFlashcards,
                        icon: const Icon(
                          Icons.layers_outlined,
                          color: Colors.white,
                          size: 18,
                        ),
                        label: Text(
                          _isGenerating
                              ? 'Generating...'
                              : 'Generate $count flashcards',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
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
}
