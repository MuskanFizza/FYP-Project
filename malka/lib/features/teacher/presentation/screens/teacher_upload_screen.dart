import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:malka/core/widgets/teacher_bottom_nav_bar.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/data/user_session.dart';
import '../../../../core/navigation/app_routes.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/error_mapper.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../core/widgets/custom_top_app_bar.dart';
import '../../../../core/widgets/filter_pill_chip.dart';
import '../../../../core/widgets/primary_button.dart';

//import '../../../../core/widgets/teacher_bottom_nav.dart';

class TeacherUploadScreen extends StatefulWidget {
  final Map<String, dynamic>? initialArgs;

  const TeacherUploadScreen({super.key, this.initialArgs});

  @override
  State<TeacherUploadScreen> createState() => _TeacherUploadScreenState();
}

class _TeacherUploadScreenState extends State<TeacherUploadScreen> {
  String? _selectedCourseCode;
  int? _selectedAllocationId; // null represents "All Sections (Broadcast)"
  bool _isUploading = false;
  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _allocations = [];
  List<Map<String, dynamic>> _topics = [];
  final Set<int> _selectedTopicIds = {};
  PlatformFile? _selectedFile;
  Uint8List? _selectedFileBytes;
  int? _selectedFileSize;
  final TextEditingController _weekNoController = TextEditingController();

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
      final courses = _uniqueCoursesFrom(allocations);
      final String? passedCode = widget.initialArgs?['course_code'] as String?;
      final String? code =
          courses.any((course) => course['course_code'] == passedCode)
          ? passedCode
          : courses.isEmpty
          ? null
          : courses.first['course_code'] as String;
      final sections = allocations
          .where((allocation) => allocation['course_code'] == code)
          .toList();
      final int? passedId = widget.initialArgs?['allocation_id'] as int?;
      final int? selectedId =
          sections.any((allocation) => allocation['allocation_id'] == passedId)
          ? passedId
          : sections.isEmpty
          ? null
          : sections.first['allocation_id'] as int;
      setState(() {
        _allocations = allocations;
        _selectedCourseCode = code;
        _selectedAllocationId = selectedId;
      });
      if (selectedId != null) await _loadTopics(selectedId);
      if (mounted) setState(() => _isLoading = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = ErrorMapper.toUserMessage(error);
        _isLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> _uniqueCoursesFrom(
    List<Map<String, dynamic>> allocations,
  ) {
    final Map<String, Map<String, dynamic>> courses = {};
    for (final allocation in allocations) {
      final String code = allocation['course_code']?.toString() ?? '';
      courses.putIfAbsent(
        code,
        () => <String, dynamic>{
          'course_code': code,
          'course_name': allocation['course_name'],
        },
      );
    }
    return courses.values.toList();
  }

  List<Map<String, dynamic>> get _sectionsForSelectedCourse => _allocations
      .where((item) => item['course_code'] == _selectedCourseCode)
      .toList();

  Future<void> _loadTopics(int allocationId) async {
    try {
      final topics = await ApiService.getAllocationTopics(allocationId);
      if (!mounted) return;
      setState(() {
        _topics = topics;
        _selectedTopicIds.clear();
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = ErrorMapper.toUserMessage(error));
      }
    }
  }

  Future<void> _pickFile() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const [
          'pdf',
          'docx',
          'pptx',
          'png',
          'jpg',
          'jpeg',
          'webp',
          'bmp',
          'mp3',
          'wav',
          'm4a',
          'ogg',
          'aac',
          'txt',
          'md',
        ],
      );
      if (file == null) return;
      final Uint8List fileBytes = await file.readAsBytes();
      final int fileSize = fileBytes.length;
      setState(() {
        _selectedFile = file;
        _selectedFileBytes = fileBytes;
        _selectedFileSize = fileSize;
      });
    } catch (error) {
      if (mounted) SnackbarHelper.showError(context, error.toString());
    }
  }

  Future<void> _onUploadAndProcess() async {
    final int? teacherId = UserSession.instance.userId;
    final PlatformFile? file = _selectedFile;
    if (teacherId == null) {
      SnackbarHelper.showError(context, 'Teacher session is unavailable.');
      return;
    }
    if (file == null || _selectedFileBytes == null) {
      SnackbarHelper.showError(context, 'Choose a file to upload.');
      return;
    }
    final sections = _sectionsForSelectedCourse;
    final targets = _selectedAllocationId == null
        ? sections
        : sections
              .where((item) => item['allocation_id'] == _selectedAllocationId)
              .toList();
    if (targets.isEmpty) {
      SnackbarHelper.showError(context, 'Select an assigned section.');
      return;
    }
    final weekText = _weekNoController.text.trim();
    final int? weekNo = weekText.isEmpty ? null : int.tryParse(weekText);
    if (weekText.isNotEmpty && (weekNo == null || weekNo < 1 || weekNo > 16)) {
      SnackbarHelper.showError(context, 'Enter a lecture week from 1 to 16.');
      return;
    }
    setState(() => _isUploading = true);
    try {
      final String extension = file.extension?.toLowerCase() ?? '';
      final String fileType = extension == 'pdf'
          ? 'pdf'
          : const <String>[
              'png',
              'jpg',
              'jpeg',
              'webp',
              'bmp',
            ].contains(extension)
          ? 'image'
          : const <String>[
              'mp3',
              'wav',
              'm4a',
              'ogg',
              'aac',
            ].contains(extension)
          ? 'audio'
          : 'text';
      for (final section in targets) {
        await ApiService.uploadMaterial(
          allocationId: section['allocation_id'] as int,
          uploadedBy: teacherId,
          title: file.name,
          fileBytes: _selectedFileBytes!,
          fileName: file.name,
          fileType: fileType,
          weekNo: weekNo,
          topicIds: targets.length == 1
              ? _selectedTopicIds.toList()
              : const <int>[],
        );
      }
      if (!mounted) return;
      SnackbarHelper.showSuccess(
        context,
        'Uploaded "${file.name}" to ${targets.length} section(s).',
      );
      Navigator.pop(context);
    } catch (error) {
      if (mounted) SnackbarHelper.showError(context, error.toString());
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  void _onBottomNavTap(int index) {
    if (index == 2) return;
    switch (index) {
      case 0:
        Navigator.pushReplacementNamed(context, AppRoutes.teacherDashboard);
        break;
      case 1:
        Navigator.pushReplacementNamed(context, AppRoutes.teacherTopicTracker);
        break;
      case 3:
        Navigator.pushReplacementNamed(context, AppRoutes.teacherProfile);
        break;
    }
  }

  @override
  void dispose() {
    _weekNoController.dispose();
    super.dispose();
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
    final uniqueCourses = _uniqueCoursesFrom(_allocations);
    if (uniqueCourses.isEmpty) {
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
    final sections = _sectionsForSelectedCourse;
    final selectedFile = _selectedFile;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const CustomTopBar(title: 'Upload Material'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppConstants.screenPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Course Dropdown + Dynamic Section Target Pills Card
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border, width: 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedCourseCode,
                        isExpanded: true,
                        icon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: AppColors.textMuted,
                        ),
                        dropdownColor: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        items: uniqueCourses.map((course) {
                          final code = course['course_code'] as String;
                          final name = course['course_name'] as String? ?? '';
                          return DropdownMenuItem<String>(
                            value: code,
                            child: Text(
                              '$code - $name',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          );
                        }).toList(),
                        onChanged: (newCode) {
                          if (newCode == null) return;
                          final newSections = _allocations
                              .where((item) => item['course_code'] == newCode)
                              .toList();
                          final int? allocationId = newSections.isEmpty
                              ? null
                              : newSections.first['allocation_id'] as int;
                          setState(() {
                            _selectedCourseCode = newCode;
                            _selectedAllocationId = allocationId;
                            _topics = [];
                          });
                          if (allocationId != null) _loadTopics(allocationId);
                        },
                      ),
                    ),
                    const Divider(height: 18, color: AppColors.border),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ...sections.map((sec) {
                            final int allocId = sec['allocation_id'] as int;
                            final String label = sec['section_name'] as String;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: FilterPillChip(
                                label: label,
                                isSelected: _selectedAllocationId == allocId,
                                onTap: () {
                                  setState(() {
                                    _selectedAllocationId = allocId;
                                    _topics = [];
                                  });
                                  _loadTopics(allocId);
                                },
                              ),
                            );
                          }),
                          if (sections.length > 1)
                            FilterPillChip(
                              label: 'All Sections (Broadcast)',
                              isSelected: _selectedAllocationId == null,
                              onTap: () =>
                                  setState(() => _selectedAllocationId = null),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Dashed Upload Dropzone
              GestureDetector(
                onTap: _pickFile,
                child: CustomPaint(
                  painter: _DashedBorderPainter(
                    color: AppColors.primary,
                    radius: 16,
                  ),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 28,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.upload_file_outlined,
                          color: AppColors.primary,
                          size: 40,
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Tap to browse lecture materials (PDF, image,\naudio, DOCX, PPTX, or text)',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            height: 1.4,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Selected File Chip with Green Checkmark
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.check_circle_outline_rounded,
                                color: AppColors.success,
                                size: 22,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  selectedFile == null
                                      ? 'Tap to select a file'
                                      : '${selectedFile.name} · ${((_selectedFileSize ?? 0) / (1024 * 1024)).toStringAsFixed(1)} MB',
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              const Text(
                'Lecture Week (Optional)',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _weekNoController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  hintText: 'Week 1-16',
                  helperText: 'Leave blank to auto-detect from your file name or slides (e.g., Week 5)',
                ),
              ),
              const SizedBox(height: 20),

              // RAG Syllabus Topic Grounding Tags
              const Text(
                'Topic hints (optional)',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Selected topics guide automatic extraction; they do not limit it.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _topics.map((topic) {
                  final int topicId = topic['topic_id'] as int;
                  final bool selected = _selectedTopicIds.contains(topicId);
                  return FilterPillChip(
                    label: topic['title']?.toString() ?? '',
                    isSelected: selected,
                    onTap: () {
                      setState(() {
                        if (selected) {
                          _selectedTopicIds.remove(topicId);
                        } else {
                          _selectedTopicIds.add(topicId);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 28),

              // Upload & Process Material Primary CTA
              PrimaryButton(
                text: _isUploading
                    ? 'Processing & Indexing...'
                    : 'Upload & Process Material',
                icon: Icons.auto_awesome,
                onPressed: _isUploading ? () {} : _onUploadAndProcess,
              ),
              if (_isUploading) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ],
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
      bottomNavigationBar: TeacherBottomNav(
        currentIndex: 2,
        onTap: _onBottomNavTap,
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final double radius;

  _DashedBorderPainter({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.3
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);

    const double dashWidth = 6;
    const double dashSpace = 4;

    for (final metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final extract = metric.extractPath(distance, distance + dashWidth);
        canvas.drawPath(extract, paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
