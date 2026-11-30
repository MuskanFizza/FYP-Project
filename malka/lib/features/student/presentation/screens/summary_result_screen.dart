import 'package:flutter/material.dart';
import 'package:malka/core/constants/app_constants.dart';
import 'package:malka/core/navigation/app_routes.dart';
import 'package:malka/core/services/api_service.dart';
import 'package:malka/core/data/user_session.dart';
import 'package:malka/core/theme/app_colors.dart';
import 'package:malka/core/widgets/custom_top_app_bar.dart';
import 'package:malka/core/widgets/student_bottom_nav_bar.dart';
import 'package:malka/core/utils/error_mapper.dart';
import 'package:malka/core/utils/snackbar_helper.dart';

class SummaryResultScreen extends StatefulWidget {
  final Map<String, dynamic>? summaryData;

  const SummaryResultScreen({super.key, this.summaryData});

  @override
  State<SummaryResultScreen> createState() => _SummaryResultScreenState();
}

class _SummaryResultScreenState extends State<SummaryResultScreen> {
  late Map<String, dynamic> _data;
  List<Map<String, dynamic>> _topics = [];
  List<Map<String, dynamic>> _keypoints = [];
  bool _isLoadingResources = false;
  bool _isGeneratingResources = false;
  bool _isGeneratingNew = false;
  String? _resourceError;

  @override
  void initState() {
    super.initState();
    _loadSummaryData();
    _loadResources();
  }

  void _loadSummaryData() {
    _data = widget.summaryData ?? <String, dynamic>{};
  }

  Future<void> _loadResources() async {
    final materialId = (_data['material_id'] as num?)?.toInt();
    if (materialId == null) return;
    setState(() {
      _isLoadingResources = true;
      _resourceError = null;
    });
    try {
      final resources = await Future.wait([
        ApiService.getMaterialTopics(materialId),
        ApiService.getMaterialKeypoints(materialId),
      ]);
      if (!mounted) return;
      setState(() {
        _topics = resources[0];
        _keypoints = resources[1];
        _isLoadingResources = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _resourceError = ErrorMapper.toUserMessage(error);
        _isLoadingResources = false;
      });
    }
  }

  Future<void> _generateResources() async {
    final materialId = (_data['material_id'] as num?)?.toInt();
    if (materialId == null) return;
    setState(() {
      _isGeneratingResources = true;
      _resourceError = null;
    });
    try {
      await ApiService.generateMaterialResources(materialId);
      await _loadResources();
    } catch (error) {
      if (mounted) {
        setState(() => _resourceError = ErrorMapper.toUserMessage(error));
      }
    } finally {
      if (mounted) setState(() => _isGeneratingResources = false);
    }
  }

  Future<void> _generateNewSummary() async {
    final materialId = (_data['material_id'] as num?)?.toInt();
    final userId = UserSession.instance.userId;
    if (materialId == null || userId == null) {
      return;
    }
    setState(() => _isGeneratingNew = true);
    try {
      final lengthMode =
          _data['length_mode']?.toString() ??
          (_data['summary_type']?.toString().toLowerCase().contains(
                    'detailed',
                  ) ==
                  true
              ? 'detailed'
              : 'short');
      final generated = await ApiService.generateSummary(
        userId: userId,
        materialId: materialId,
        lengthMode: lengthMode,
        forceRegenerate: true,
      );
      if (!mounted) return;
      setState(() {
        _data = {
          ..._data,
          ...generated,
          'material_id': materialId,
          'summary_type': _data['summary_type']?.toString() ?? lengthMode,
          'overview': generated['content']?.toString() ?? '',
        };
      });
    } catch (error) {
      if (mounted) {
        SnackbarHelper.showError(context, ErrorMapper.toUserMessage(error));
      }
    } finally {
      if (mounted) setState(() => _isGeneratingNew = false);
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
    final String screenTitle = _data['summary_type']?.toString() ?? 'Summary';
    final String materialTitle = _data['title']?.toString() ?? 'Material';
    final String overview = _data['overview']?.toString() ?? '';
    final List<dynamic> concepts = _data['key_concepts'] is List
        ? _data['key_concepts'] as List<dynamic>
        : [];
    final String formula = _data['formula']?.toString() ?? '';
    final String formulaNote = _data['formula_note']?.toString() ?? '';
    final String examTip = _data['exam_tip']?.toString() ?? '';
    final List<dynamic> importantPoints = _data['important_points'] is List
        ? _data['important_points'] as List<dynamic>
        : [];
    final List<dynamic> examples = _data['examples'] is List
        ? _data['examples'] as List<dynamic>
        : [];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: CustomTopBar(title: screenTitle),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.screenPadding,
            vertical: AppConstants.spacingMd,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 2. Material Title Pill Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppConstants.cardRadius),
                  border: Border.all(color: AppColors.border, width: 1),
                ),
                child: Text(
                  materialTitle,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _isGeneratingNew ? null : _generateNewSummary,
                  icon: _isGeneratingNew
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded),
                  label: Text(
                    _isGeneratingNew ? 'Generating...' : 'Generate New',
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _buildExtractedResources(),
              const SizedBox(height: 14),

              // 3. Overview Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppConstants.cardRadius),
                  border: Border.all(color: AppColors.border, width: 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Overview',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      overview,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        height: 1.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 4. Key Concepts Card
              if (concepts.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(
                      AppConstants.cardRadius,
                    ),
                    border: Border.all(color: AppColors.border, width: 1),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Key concepts',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            '${concepts.length} concepts',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      ...concepts.asMap().entries.map((entry) {
                        final int idx = entry.key + 1;
                        final String text = entry.value.toString();
                        return Padding(
                          padding: EdgeInsets.only(
                            bottom: idx < concepts.length ? 12 : 0,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 24,
                                height: 24,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: AppColors.primaryLight,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '$idx',
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  text,
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 14,
                                    fontWeight: FontWeight.w400,
                                    height: 1.4,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              const SizedBox(height: 14),

              // 5. 2-Column Formula & Exam Tip Row
              if (formula.isNotEmpty || examTip.isNotEmpty)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Left Card: Formula
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(
                              AppConstants.cardRadius,
                            ),
                            border: Border.all(
                              color: AppColors.border,
                              width: 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryLight,
                                  borderRadius: BorderRadius.circular(
                                    AppConstants.pillRadius,
                                  ),
                                ),
                                child: const Text(
                                  'FORMULA',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                formula,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                formulaNote,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w400,
                                  height: 1.35,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Right Card: Exam Tip
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(
                              AppConstants.cardRadius,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'EXAM TIP',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFB45309),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                examTip,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w400,
                                  height: 1.45,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),

              // 6. Important Points Card
              if (importantPoints.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(
                      AppConstants.cardRadius,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Important points',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...importantPoints.asMap().entries.map((entry) {
                        final bool isLast =
                            entry.key == importantPoints.length - 1;
                        return Padding(
                          padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Icon(
                                  Icons.check_rounded,
                                  size: 15,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  entry.value.toString(),
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              const SizedBox(height: 14),

              // 7. Examples Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppConstants.cardRadius),
                  border: Border.all(color: AppColors.border, width: 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Examples',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...examples.asMap().entries.map((entry) {
                      final bool isLast = entry.key == examples.length - 1;
                      final Map<String, dynamic> example =
                          entry.value is Map<String, dynamic>
                          ? entry.value as Map<String, dynamic>
                          : {
                              'title': 'Example ${entry.key + 1}',
                              'steps': entry.value.toString(),
                            };
                      return Padding(
                        padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              example['title']?.toString() ?? '',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              example['steps']?.toString() ?? '',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                fontWeight: FontWeight.w400,
                                height: 1.45,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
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

  Widget _buildExtractedResources() {
    final materialId = (_data['material_id'] as num?)?.toInt();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Topics & key points',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          if (materialId == null)
            const Text('Material details are unavailable.')
          else if (_isLoadingResources)
            const Center(child: CircularProgressIndicator())
          else if (_resourceError != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_resourceError!),
                TextButton(
                  onPressed: _loadResources,
                  child: const Text('Retry'),
                ),
              ],
            )
          else if (_topics.isEmpty && _keypoints.isEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Topics and key points are not available yet.'),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _isGeneratingResources ? null : _generateResources,
                  child: Text(
                    _isGeneratingResources
                        ? 'Preparing...'
                        : 'Generate study resources',
                  ),
                ),
              ],
            )
          else ...[
            if (_topics.isNotEmpty) ...[
              const Text(
                'Topics',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              ..._topics.map(
                (topic) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.topic_outlined),
                  title: Text(
                    topic['topic_name']?.toString() ??
                        topic['title']?.toString() ??
                        'Topic',
                  ),
                ),
              ),
            ],
            if (_keypoints.isNotEmpty) ...[
              const Text(
                'Key points',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              ..._keypoints.map(
                (point) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.check_circle_outline),
                  title: Text(
                    point['content']?.toString() ??
                        point['keypoint_text']?.toString() ??
                        point['key_point']?.toString() ??
                        '',
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
