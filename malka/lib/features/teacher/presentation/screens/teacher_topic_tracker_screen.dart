import 'package:flutter/material.dart';

import '../../../../core/data/user_session.dart';

import 'package:malka/core/widgets/teacher_bottom_nav_bar.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/navigation/app_routes.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/error_mapper.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../core/widgets/custom_top_app_bar.dart';
import '../../../../core/widgets/filter_pill_chip.dart';
import '../../../../core/widgets/primary_button.dart';

class TeacherTopicTrackerScreen extends StatefulWidget {
  final Map<String, dynamic>? initialAllocation;

  const TeacherTopicTrackerScreen({super.key, this.initialAllocation});

  @override
  State<TeacherTopicTrackerScreen> createState() =>
      _TeacherTopicTrackerScreenState();
}

class _TeacherTopicTrackerScreenState extends State<TeacherTopicTrackerScreen> {
  List<Map<String, dynamic>> _allocations = [];
  List<Map<String, dynamic>> _topics = [];
  int? _selectedAllocationId;
  int _selectedModuleIndex = 0;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAllocations();
  }

  Future<void> _loadAllocations() async {
    final int? teacherId = UserSession.instance.userId;
    if (teacherId == null) {
      setState(() {
        _error = 'Teacher session is unavailable. Please sign in again.';
        _isLoading = false;
      });
      return;
    }
    try {
      final allocations = await ApiService.getTeacherAllocations(teacherId);
      if (!mounted) return;
      final int? requestedId =
          widget.initialAllocation?['allocation_id'] as int?;
      final selected =
          allocations.any(
            (allocation) => allocation['allocation_id'] == requestedId,
          )
          ? requestedId
          : allocations.isEmpty
          ? null
          : allocations.first['allocation_id'] as int;
      setState(() {
        _allocations = allocations;
        _selectedAllocationId = selected;
      });
      if (selected != null) await _loadTopics(selected);
      if (mounted) setState(() => _isLoading = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = ErrorMapper.toUserMessage(error);
        _isLoading = false;
      });
    }
  }

  Future<void> _loadTopics(int allocationId) async {
    try {
      final topics = await ApiService.getAllocationTopics(allocationId);
      if (!mounted) return;
      setState(() => _topics = topics);
    } catch (error) {
      if (mounted) {
        setState(() => _error = ErrorMapper.toUserMessage(error));
      }
    }
  }

  Map<String, dynamic> get _activeAllocation => _allocations.firstWhere(
    (allocation) => allocation['allocation_id'] == _selectedAllocationId,
    orElse: () => <String, dynamic>{},
  );

  List<Map<String, dynamic>> get _modules {
    final Map<int, List<Map<String, dynamic>>> byWeek = {};
    for (final topic in _topics) {
      final int week = (topic['week_no'] as num?)?.toInt() ?? 1;
      byWeek.putIfAbsent(week, () => []).add(topic);
    }
    return byWeek.entries
        .map(
          (entry) => <String, dynamic>{
            'module_id': entry.key,
            'lecture_code': 'Week ${entry.key}',
            'module_title': 'Week ${entry.key} topics',
            'topics': entry.value,
          },
        )
        .toList();
  }

  Future<void> _onSelectSection(int allocationId) async {
    if (_selectedAllocationId == allocationId) return;
    setState(() {
      _selectedAllocationId = allocationId;
      _topics = [];
      _selectedModuleIndex = 0;
      _error = null;
      _isLoading = true;
    });
    await _loadTopics(allocationId);
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _onToggleTopic({
    required int moduleId,
    required int topicId,
    required String topicTitle,
    required bool newValue,
  }) async {
    try {
      await ApiService.toggleTopic(
        allocationId: _selectedAllocationId!,
        topicId: topicId,
        isTaught: newValue,
      );
      if (!mounted) return;
      setState(() {
        final topic = _topics.firstWhere((item) => item['topic_id'] == topicId);
        topic['is_taught'] = newValue;
      });
      if (newValue) {
        SnackbarHelper.showSuccess(context, 'Marked "$topicTitle" as taught.');
      }
    } catch (error) {
      if (mounted) SnackbarHelper.showError(context, error.toString());
    }
  }

  Future<void> _onToggleModule({
    required int moduleId,
    required String moduleTitle,
    required bool newValue,
  }) async {
    final List<int> topicIds = _modules
        .firstWhere((module) => module['module_id'] == moduleId)['topics']
        .map((topic) => topic['topic_id'] as int)
        .toList();
    try {
      await ApiService.toggleTopicsBulk(
        allocationId: _selectedAllocationId!,
        topicIds: topicIds,
        isTaught: newValue,
      );
      if (!mounted) return;
      setState(() {
        for (final topic in _topics) {
          if (topicIds.contains(topic['topic_id'])) {
            topic['is_taught'] = newValue;
          }
        }
      });
      if (newValue) {
        SnackbarHelper.showSuccess(
          context,
          'All topics in $moduleTitle marked taught.',
        );
      }
    } catch (error) {
      if (mounted) SnackbarHelper.showError(context, error.toString());
    }
  }

  void _onBottomNavTap(int index) {
    if (index == 1) return;
    switch (index) {
      case 0:
        Navigator.pushReplacementNamed(context, AppRoutes.teacherDashboard);
        break;
      case 2:
        Navigator.pushReplacementNamed(
          context,
          AppRoutes.teacherUploadMaterial,
        );
        break;
      case 3:
        Navigator.pushReplacementNamed(context, AppRoutes.teacherProfile);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!),
              TextButton(
                onPressed: _loadAllocations,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    if (_allocations.isEmpty) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('No teaching allocations available.'),
              TextButton(
                onPressed: _loadAllocations,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final allocations = _allocations;
    final activeAlloc = _activeAllocation;
    final modules = _modules;
    final int safeModuleIdx = modules.isEmpty
        ? 0
        : _selectedModuleIndex.clamp(0, modules.length - 1);
    final Map<String, dynamic>? currentModule = modules.isNotEmpty
        ? modules[safeModuleIdx]
        : null;
    final List<Map<String, dynamic>> topics = currentModule != null
        ? List<Map<String, dynamic>>.from(currentModule['topics'] as List)
        : [];

    final bool allModuleTopicsTaught =
        topics.isNotEmpty && topics.every((t) => t['is_taught'] == true);
    final int taughtPct = _topics.isEmpty
        ? 0
        : ((_topics.where((topic) => topic['is_taught'] == true).length /
                      _topics.length) *
                  100)
              .round();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: CustomTopBar(
        title: 'Topic Tracker',
        trailing: IconButton(
          onPressed: () =>
              Navigator.pushNamed(context, AppRoutes.teacherNotifications),
          icon: const Icon(
            Icons.notifications_none_rounded,
            color: AppColors.textPrimary,
            size: 24,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppConstants.screenPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Section Switcher Pills + Taught Progress Badge
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${activeAlloc['course_code']} • ${activeAlloc['course_name']}',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMuted,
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
                      '$taughtPct% taught',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: allocations.map((alloc) {
                    final int allocId = alloc['allocation_id'] as int;
                    final String secName = alloc['section_name'] as String;
                    final bool isSelected = allocId == _selectedAllocationId;

                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterPillChip(
                        label: secName,
                        isSelected: isSelected,
                        onTap: () => _onSelectSection(allocId),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 16),

              // Course / Lecture Dropdown Card (matches mockup top card)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border, width: 1),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: safeModuleIdx,
                    isExpanded: true,
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: AppColors.textMuted,
                    ),
                    dropdownColor: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    items: List.generate(modules.length, (idx) {
                      final mod = modules[idx];
                      return DropdownMenuItem<int>(
                        value: idx,
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.menu_book_outlined,
                                color: AppColors.primary,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                mod['lecture_code'] as String,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    onChanged: (idx) {
                      if (idx == null) return;
                      setState(() => _selectedModuleIndex = idx);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Module Title + Master Toggle Switch
              if (currentModule != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        currentModule['module_title'] as String,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Switch.adaptive(
                      value: allModuleTopicsTaught,
                      activeColor: Colors.white,
                      activeTrackColor: AppColors.primary,
                      inactiveThumbColor: Colors.white,
                      inactiveTrackColor: AppColors.border,
                      onChanged: (val) => _onToggleModule(
                        moduleId: currentModule['module_id'] as int,
                        moduleTitle: currentModule['module_title'] as String,
                        newValue: val,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Topic Cards List
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: topics.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final topic = topics[index];
                    final bool isTaught =
                        topic['is_taught'] == true || topic['is_taught'] == 1;

                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border, width: 1),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  topic['title'] as String,
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    height: 1.35,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                if (isTaught)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFDCFCE7),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: const Text(
                                      'Taught',
                                      style: TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.success,
                                      ),
                                    ),
                                  )
                                else
                                  const Text(
                                    'Not taught yet',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w400,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Switch.adaptive(
                            value: isTaught,
                            activeColor: Colors.white,
                            activeTrackColor: AppColors.primary,
                            inactiveThumbColor: Colors.white,
                            inactiveTrackColor: AppColors.border,
                            onChanged: (val) => _onToggleTopic(
                              moduleId: currentModule['module_id'] as int,
                              topicId: topic['topic_id'] as int,
                              topicTitle: topic['title'] as String,
                              newValue: val,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],

              const SizedBox(height: 24),

              // Bottom CTA Button -> TeacherUploadScreen
              PrimaryButton(
                text: 'Add New Material +',
                icon: Icons.auto_awesome,
                onPressed: () {
                  Navigator.pushNamed(
                    context,
                    AppRoutes.teacherUploadMaterial,
                    arguments: {
                      'allocation_id': activeAlloc['allocation_id'],
                      'course_code': activeAlloc['course_code'],
                      'section_name': activeAlloc['section_name'],
                    },
                  );
                },
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
      bottomNavigationBar: TeacherBottomNav(
        currentIndex: 1,
        onTap: _onBottomNavTap,
      ),
    );
  }
}
