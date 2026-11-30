import 'package:flutter/material.dart';
import 'package:malka/core/constants/app_constants.dart';
import 'package:malka/core/data/user_session.dart';
import 'package:malka/core/navigation/app_routes.dart';
import 'package:malka/core/services/api_service.dart';
import 'package:malka/core/theme/app_colors.dart';
import 'package:malka/core/widgets/custom_top_app_bar.dart';
import 'package:malka/core/widgets/primary_button.dart';
import 'package:malka/core/widgets/student_bottom_nav_bar.dart';
import 'package:malka/core/utils/snackbar_helper.dart';
import 'package:malka/core/utils/error_mapper.dart';

class SummaryConfigScreen extends StatefulWidget {
  final Map<String, dynamic>? initialMaterial;

  const SummaryConfigScreen({super.key, this.initialMaterial});

  @override
  State<SummaryConfigScreen> createState() => _SummaryConfigScreenState();
}

class _SummaryConfigScreenState extends State<SummaryConfigScreen> {
  List<Map<String, dynamic>> _materials = [];

  // Summary style options matching mockup ("Short" & "Detailed")
  final List<Map<String, dynamic>> _summaryStyles = [
    {
      'id': 'short',
      'title': 'Short',
      'summary_type': 'Short Summary',
      'subtitle': 'A focused 2–3 minute overview',
      'icon': Icons.bolt_rounded,
    },
    {
      'id': 'detailed',
      'title': 'Detailed',
      'summary_type': 'Detailed Summary',
      'subtitle': 'Full explanation with examples',
      'icon': Icons.format_list_bulleted_rounded,
    },
  ];

  Map<String, dynamic>? _selectedMaterial;
  String _selectedStyleId = 'detailed';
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
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final materials = await ApiService.getStudentMaterials(studentId);
      if (!mounted) return;
      final int? initialId = (widget.initialMaterial?['material_id'] as num?)
          ?.toInt();
      setState(() {
        _materials = materials;
        _selectedMaterial = materials.firstWhere(
          (material) => material['material_id'] == initialId,
          orElse: () =>
              materials.isNotEmpty ? materials.first : <String, dynamic>{},
        );
        if (_selectedMaterial!.isEmpty) _selectedMaterial = null;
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

  Future<void> _onGenerateSummary() async {
    final int? userId = UserSession.instance.userId;
    final Map<String, dynamic>? material = _selectedMaterial;
    if (userId == null || material == null) {
      SnackbarHelper.showError(context, 'Select a material first.');
      return;
    }
    final selectedStyle = _summaryStyles.firstWhere(
      (s) => s['id'] == _selectedStyleId,
      orElse: () => _summaryStyles.last,
    );
    setState(() => _isGenerating = true);
    try {
      final materialId = (material['material_id'] as num).toInt();
      final savedSummaries = await ApiService.getMaterialSummaries(materialId);
      final matchingSummaries = savedSummaries
          .where(
            (summary) =>
                summary['summary_type']?.toString().toLowerCase() ==
                _selectedStyleId,
          )
          .toList();
      final generated = matchingSummaries.isNotEmpty
          ? matchingSummaries.first
          : await ApiService.generateSummary(
              userId: userId,
              materialId: materialId,
              lengthMode: _selectedStyleId,
            );
      if (!mounted) return;
      Navigator.pushNamed(
        context,
        AppRoutes.studentSummaryResult,
        arguments: <String, dynamic>{
          ...generated,
          'material_id': materialId,
          'course_code': material['course_code']?.toString() ?? '',
          'summary_type': selectedStyle['summary_type'],
          'title': material['title']?.toString() ?? '',
          'overview': generated['content']?.toString() ?? '',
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
    final String courseSubtitle =
        _selectedMaterial?['course_name']?.toString() ?? '';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const CustomTopBar(title: 'Generate summary'),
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
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppConstants.screenPadding,
                      vertical: 8,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight - 16,
                      ),
                      child: IntrinsicHeight(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Course Subtitle below AppBar
                            Padding(
                              padding: const EdgeInsets.only(
                                left: 54,
                                bottom: 16,
                              ),
                              child: Text(
                                courseSubtitle,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w400,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),

                            // Section 1: Learning material dropdown
                            const Text(
                              'Learning material',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _buildMaterialDropdown(),
                            const SizedBox(height: 20),

                            // Section 2: Summary style radio cards
                            const Text(
                              'Summary style',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 12),

                            ..._summaryStyles.map((style) {
                              final bool isSelected =
                                  style['id'] == _selectedStyleId;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: _buildStyleOptionCard(
                                  title: style['title'] as String,
                                  subtitle: style['subtitle'] as String,
                                  icon: style['icon'] as IconData,
                                  isSelected: isSelected,
                                  onTap: () {
                                    setState(() {
                                      _selectedStyleId = style['id'] as String;
                                    });
                                  },
                                ),
                              );
                            }),

                            const Spacer(),
                            const SizedBox(height: 20),

                            // Bottom Primary CTA Button
                            PrimaryButton(
                              text: _isGenerating
                                  ? 'Generating...'
                                  : 'Generate Summary',
                              icon: Icons.auto_awesome_outlined,
                              height: 52,
                              onPressed: _isGenerating
                                  ? () {}
                                  : _onGenerateSummary,
                            ),
                            const SizedBox(height: 16),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
      bottomNavigationBar: StudentBottomNav(
        currentIndex: 3,
        onTap: _onBottomNavTap,
      ),
    );
  }

  Widget _buildMaterialDropdown() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: (_selectedMaterial?['material_id'] as num?)?.toInt(),
          isExpanded: true,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: AppColors.textMuted,
            size: 22,
          ),
          dropdownColor: AppColors.surface,
          borderRadius: BorderRadius.circular(AppConstants.cardRadius),
          items: _materials.map((material) {
            return DropdownMenuItem<int>(
              value: material['material_id'] as int,
              child: Row(
                children: [
                  const Icon(
                    Icons.description_outlined,
                    color: AppColors.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      material['title']?.toString() ?? '',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                      maxLines: 1,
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
    );
  }

  Widget _buildStyleOptionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withOpacity(0.14)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.border,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            // Leading Icon Box
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isSelected ? AppColors.surface : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: isSelected ? AppColors.primary : AppColors.textMuted,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),

            // Title & Subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),

            // Trailing Radio Indicator
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? AppColors.primary : Colors.transparent,
                border: Border.all(
                  color: isSelected
                      ? AppColors.primary
                      : const Color(0xFFCBD5E1),
                  width: 1.5,
                ),
              ),
              child: isSelected
                  ? Align(
                      alignment: const Alignment(-0.35, -0.35),
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
