import 'package:flutter/material.dart';
import 'package:malka/core/constants/app_constants.dart';
import 'package:malka/core/data/user_session.dart';
import 'package:malka/core/navigation/app_routes.dart';
import 'package:malka/core/services/api_service.dart';
import 'package:malka/core/theme/app_colors.dart';
import 'package:malka/core/widgets/custom_top_app_bar.dart';
import 'package:malka/core/widgets/filter_pill_chip.dart';
import 'package:malka/core/widgets/student_bottom_nav_bar.dart';
import 'package:malka/core/utils/error_mapper.dart';

class MaterialsCoursesScreen extends StatefulWidget {
  const MaterialsCoursesScreen({super.key});

  @override
  State<MaterialsCoursesScreen> createState() => _MaterialsCoursesScreenState();
}

class _MaterialsCoursesScreenState extends State<MaterialsCoursesScreen> {
  int _selectedFilter = 0; // 0=All, 1=Teacher, 2=My uploads
  bool _isLoading = true;
  String? _error;
  String _semesterLabel = '';
  List<_CourseItem> _courses = [];

  static const List<Map<String, dynamic>> _palettes = [
    {
      'icon': Icons.psychology_outlined,
      'bg': Color(0xFFEDE9FE),
      'fg': Color(0xFF7C3AED),
    },
    {
      'icon': Icons.settings_suggest_outlined,
      'bg': Color(0xFFE0F2FE),
      'fg': Color(0xFF0284C7),
    },
    {
      'icon': Icons.menu_book_outlined,
      'bg': Color(0xFFDCFCE7),
      'fg': Color(0xFF16A34A),
    },
    {
      'icon': Icons.hub_outlined,
      'bg': Color(0xFFFEF3C7),
      'fg': Color(0xFFD97706),
    },
  ];

  @override
  void initState() {
    super.initState();
    _loadCoursesAndCounts();
  }

  int? _resolveCurrentUserId() {
    return UserSession.instance.userId;
  }

  bool _isOwnedByStudent(Map<String, dynamic> m, int studentId) {
    final String role =
        (m['uploader_role'] ?? '').toString().trim().toLowerCase();
    if (role == 'teacher') return false;

    final dynamic rawUploader =
        m['uploaded_by'] ?? m['user_id'] ?? m['student_id'];
    if (rawUploader != null) {
      final int? uploaderId = int.tryParse(rawUploader.toString());
      if (uploaderId != null) {
        return uploaderId == studentId;
      }
    }

    // Fallback when backend omits uploaded_by but marks uploader_role == 'student'
    // (the backend already filters private student materials to the requesting student_id)
    return role == 'student';
  }

  Future<void> _loadCoursesAndCounts() async {
    final int? studentId = _resolveCurrentUserId();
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
      final rawEnrollments = await ApiService.getStudentCourses(studentId);

      final materialLists = await Future.wait(
        rawEnrollments.map((e) {
          final int allocationId = (e['allocation_id'] as num).toInt();
          return ApiService.getAllocationMaterials(
            allocationId,
            studentId: studentId,
          );
        }),
      );

      final List<_CourseItem> loaded = [];
      String detectedSemester = '';

      for (int i = 0; i < rawEnrollments.length; i++) {
        final e = rawEnrollments[i];
        final materials = materialLists[i];

        final int allocationId = (e['allocation_id'] as num).toInt();
        final String code = (e['course_code'] ?? '').toString();
        final String name = (e['course_name'] ?? 'Course').toString();
        final String section = (e['section_name'] ?? '').toString();

        if (detectedSemester.isEmpty && e['session_name'] != null) {
          detectedSemester = e['session_name'].toString();
        }

        int teacherCount = 0;
        int myUploadCount = 0;

        for (final m in materials) {
          final role =
              (m['uploader_role'] ?? '').toString().trim().toLowerCase();
          if (role == 'teacher') {
            teacherCount++;
          } else if (_isOwnedByStudent(m, studentId)) {
            myUploadCount++;
          }
        }

        final palette = _palettes[i % _palettes.length];
        loaded.add(
          _CourseItem(
            allocationId: allocationId,
            code: code,
            name: name,
            sectionName: section,
            teacherFiles: teacherCount,
            myFiles: myUploadCount,
            allFiles: materials.length,
            icon: palette['icon'] as IconData,
            iconBg: palette['bg'] as Color,
            iconColor: palette['fg'] as Color,
          ),
        );
      }

      if (!mounted) return;
      setState(() {
        _courses = loaded;
        _semesterLabel = detectedSemester;
        _isLoading = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = ErrorMapper.toUserMessage(err);
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const CustomTopBar(title: 'Materials', showBackButton: false),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppConstants.screenPadding,
              8,
              AppConstants.screenPadding,
              0,
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  FilterPillChip(
                    label: 'All courses',
                    isSelected: _selectedFilter == 0,
                    count: _courses.length,
                    onTap: () => setState(() => _selectedFilter = 0),
                  ),
                  const SizedBox(width: 8),
                  FilterPillChip(
                    label: 'Teacher uploads',
                    isSelected: _selectedFilter == 1,
                    onTap: () => setState(() => _selectedFilter = 1),
                  ),
                  const SizedBox(width: 8),
                  FilterPillChip(
                    label: 'My uploads',
                    isSelected: _selectedFilter == 2,
                    onTap: () => setState(() => _selectedFilter = 2),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.screenPadding,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Enrolled courses',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (_semesterLabel.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      _semesterLabel,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadCoursesAndCounts,
              color: AppColors.primary,
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.primary),
                    )
                  : _error != null
                      ? ListView(
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(32),
                              child: Column(
                                children: [
                                  Text(_error!, textAlign: TextAlign.center),
                                  const SizedBox(height: 12),
                                  ElevatedButton(
                                    onPressed: _loadCoursesAndCounts,
                                    child: const Text('Retry'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                      : _courses.isEmpty
                          ? ListView(
                              children: const [
                                Padding(
                                  padding: EdgeInsets.all(40),
                                  child: Center(
                                    child: Text('No enrolled courses found.'),
                                  ),
                                ),
                              ],
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppConstants.screenPadding,
                                vertical: 4,
                              ),
                              itemCount: _courses.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, i) {
                                final c = _courses[i];
                                final int total = _selectedFilter == 1
                                    ? c.teacherFiles
                                    : (_selectedFilter == 2
                                        ? c.myFiles
                                        : c.allFiles);

                                return _CourseCard(
                                  course: c,
                                  fileCount: total,
                                  filterLabel: _selectedFilter == 1
                                      ? 'Teacher'
                                      : (_selectedFilter == 2 ? 'Mine' : 'All'),
                                  onTap: () async {
                                    await Navigator.pushNamed(
                                      context,
                                      AppRoutes.studentCourseMaterials,
                                      arguments: {
                                        'allocation_id': c.allocationId,
                                        'courseName': c.name,
                                        'courseCode': c.code,
                                        'initialFilter': _selectedFilter,
                                      },
                                    );
                                    _loadCoursesAndCounts();
                                  },
                                );
                              },
                            ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.pushNamed(context, AppRoutes.studentUploadMaterial);
          _loadCoursesAndCounts();
        },
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add, size: 20),
        label: const Text(
          'Add Material',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      bottomNavigationBar: StudentBottomNav(
        currentIndex: 1,
        onTap: (i) {
          if (i == 0) {
            Navigator.pushReplacementNamed(context, AppRoutes.studentDashboard);
          } else if (i == 2) {
            Navigator.pushReplacementNamed(context, AppRoutes.studentAiTutor);
          } else if (i == 3) {
            Navigator.pushReplacementNamed(context, AppRoutes.studentPractice);
          } else if (i == 4) {
            Navigator.pushReplacementNamed(context, AppRoutes.studentProgress);
          }
        },
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  final _CourseItem course;
  final int fileCount;
  final String filterLabel;
  final VoidCallback onTap;

  const _CourseCard({
    required this.course,
    required this.fileCount,
    required this.filterLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: course.iconBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(course.icon, color: course.iconColor, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    course.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    course.sectionName.isNotEmpty
                        ? '${course.code} · Section ${course.sectionName}'
                        : course.code,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '$fileCount',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                Text(
                  filterLabel == 'All' ? 'files' : '$filterLabel files',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_right,
              color: AppColors.textMuted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

class _CourseItem {
  final int allocationId;
  final String code;
  final String name;
  final String sectionName;
  final int teacherFiles;
  final int myFiles;
  final int allFiles;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;

  const _CourseItem({
    required this.allocationId,
    required this.code,
    required this.name,
    required this.sectionName,
    required this.teacherFiles,
    required this.myFiles,
    required this.allFiles,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
  });
}