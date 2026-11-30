import 'package:flutter/material.dart';
import 'package:malka/core/constants/app_constants.dart';
import 'package:malka/core/data/user_session.dart';
import 'package:malka/core/navigation/app_routes.dart';
import 'package:malka/core/services/api_service.dart';
import 'package:malka/core/theme/app_colors.dart';
import 'package:malka/core/widgets/custom_top_app_bar.dart';
import 'package:malka/core/widgets/filter_pill_chip.dart';
import 'package:malka/core/utils/error_mapper.dart';
import 'package:malka/core/utils/snackbar_helper.dart';

class CourseMaterialsScreen extends StatefulWidget {
  final String? courseName;
  final String? courseCode;
  final int? allocationId;

  const CourseMaterialsScreen({
    super.key,
    this.courseName,
    this.courseCode,
    this.allocationId,
  });

  @override
  State<CourseMaterialsScreen> createState() => _CourseMaterialsScreenState();
}

class _CourseMaterialsScreenState extends State<CourseMaterialsScreen> {
  int _selectedFilter = 0; // 0=All, 1=Teacher, 2=Mine
  bool _isLoading = true;
  bool _initializedArgs = false;
  String? _error;

  String _courseName = '';
  String _courseCode = '';
  int? _allocationId;
  int? _currentStudentId;
  List<_MaterialItem> _allMaterials = [];

  int? _resolveCurrentUserId() {
    return UserSession.instance.userId;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedArgs) {
      final rawArgs = ModalRoute.of(context)?.settings.arguments;
      final Map<String, dynamic>? args = rawArgs is Map<String, dynamic>
          ? rawArgs
          : (rawArgs is Map ? Map<String, dynamic>.from(rawArgs) : null);

      _courseName =
          (widget.courseName ??
                  args?['courseName'] ??
                  args?['course_name'] ??
                  '')
              .toString();
      _courseCode =
          (widget.courseCode ??
                  args?['courseCode'] ??
                  args?['course_code'] ??
                  '')
              .toString();
      _allocationId =
          widget.allocationId ?? (args?['allocation_id'] as num?)?.toInt();

      if (args?['initialFilter'] is int) {
        _selectedFilter = args!['initialFilter'] as int;
      }

      _initializedArgs = true;
      _loadMaterials();
    }
  }

  Future<void> _loadMaterials() async {
    final int? studentId = _resolveCurrentUserId();
    if (studentId == null) {
      setState(() {
        _error = 'Student session is unavailable. Please sign in again.';
        _isLoading = false;
      });
      return;
    }

    setState(() {
      _currentStudentId = studentId;
      _isLoading = true;
      _error = null;
    });

    try {
      final courses = await ApiService.getStudentCourses(studentId);
      final matchedCourses = _allocationId != null
          ? courses
                .where(
                  (item) =>
                      (item['allocation_id'] as num?)?.toInt() == _allocationId,
                )
                .toList()
          : courses
                .where((item) => item['course_code'] == _courseCode)
                .toList();

      if (matchedCourses.isNotEmpty) {
        _courseName = _courseName.isNotEmpty
            ? _courseName
            : (matchedCourses.first['course_name'] ?? '').toString();
        _courseCode = _courseCode.isNotEmpty
            ? _courseCode
            : (matchedCourses.first['course_code'] ?? '').toString();
        _allocationId ??= (matchedCourses.first['allocation_id'] as num?)
            ?.toInt();
      }

      final materials = <Map<String, dynamic>>[];
      for (final enrollment in matchedCourses) {
        final int allocId = (enrollment['allocation_id'] as num).toInt();
        materials.addAll(
          await ApiService.getAllocationMaterials(
            allocId,
            studentId: studentId,
          ),
        );
      }

      if (!mounted) return;
      setState(() {
        _allMaterials = materials
            .map((m) => _MaterialItem.fromMap(m, currentStudentId: studentId))
            .toList();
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

  List<_MaterialItem> get _filtered {
    if (_selectedFilter == 1) {
      return _allMaterials.where((m) => m.source == 'teacher').toList();
    } else if (_selectedFilter == 2) {
      return _allMaterials.where((m) => m.isOwnedByMe).toList();
    }
    return _allMaterials;
  }

  void _openInAppViewer(_MaterialItem material) {
    Navigator.pushNamed(
      context,
      AppRoutes.studentNotesViewer,
      arguments: <String, dynamic>{
        ...material.data,
        'course_code': _courseCode,
        'course_name': _courseName,
      },
    );
  }

  Future<void> _confirmAndDeleteMaterial(_MaterialItem material) async {
    final int? studentId = _currentStudentId;
    if (studentId == null || !material.isOwnedByMe) return;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Delete material?',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        content: Text(
          'Are you sure you want to delete "${material.title}"?',
          style: const TextStyle(
            fontSize: 13.5,
            color: AppColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await ApiService.deleteMaterial(
        material.materialId,
        studentId: studentId,
      );
      if (!mounted) return;
      setState(() {
        _allMaterials.removeWhere((m) => m.materialId == material.materialId);
      });
      SnackbarHelper.showSuccess(context, 'Material deleted successfully');
    } catch (e) {
      if (mounted) SnackbarHelper.showError(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final int teacherCount = _allMaterials
        .where((m) => m.source == 'teacher')
        .length;
    final int myCount = _allMaterials.where((m) => m.isOwnedByMe).length;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: CustomTopBar(
        title: _courseCode.isNotEmpty ? _courseCode : 'Course Materials',
        subtitle: _courseName,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppConstants.screenPadding,
              12,
              AppConstants.screenPadding,
              0,
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  FilterPillChip(
                    label: 'All',
                    isSelected: _selectedFilter == 0,
                    count: _allMaterials.length,
                    onTap: () => setState(() => _selectedFilter = 0),
                  ),
                  const SizedBox(width: 8),
                  FilterPillChip(
                    label: 'Teacher',
                    isSelected: _selectedFilter == 1,
                    count: teacherCount,
                    onTap: () => setState(() => _selectedFilter = 1),
                  ),
                  const SizedBox(width: 8),
                  FilterPillChip(
                    label: 'Mine',
                    isSelected: _selectedFilter == 2,
                    count: myCount,
                    onTap: () => setState(() => _selectedFilter = 2),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  )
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
                : _filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('No materials available yet.'),
                        TextButton(
                          onPressed: _loadMaterials,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadMaterials,
                    color: AppColors.primary,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppConstants.screenPadding,
                        vertical: 4,
                      ),
                      itemCount: _filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final m = _filtered[i];
                        return _MaterialTile(
                          item: m,
                          canDelete: m.isOwnedByMe,
                          onView: () => _openInAppViewer(m),
                          onDelete: () => _confirmAndDeleteMaterial(m),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          await Navigator.pushNamed(
            context,
            AppRoutes.studentUploadMaterial,
            arguments: {
              'course_code': _courseCode,
              'allocation_id': _allocationId,
            },
          );
          _loadMaterials();
        },
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _MaterialTile extends StatelessWidget {
  final _MaterialItem item;
  final bool canDelete;
  final VoidCallback onView;
  final VoidCallback onDelete;

  const _MaterialTile({
    required this.item,
    required this.canDelete,
    required this.onView,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onView,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: item.iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(item.icon, color: item.iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: item.source == 'teacher'
                              ? AppColors.primaryLight
                              : const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          item.source == 'teacher' ? 'Teacher' : 'Student',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: item.source == 'teacher'
                                ? AppColors.primary
                                : const Color(0xFF16A34A),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        item.type,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                      if (item.date.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '· ${item.date}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'View material',
              onPressed: onView,
              visualDensity: VisualDensity.compact,
              icon: const Icon(
                Icons.visibility_outlined,
                color: AppColors.primary,
                size: 20,
              ),
            ),
            if (canDelete)
              IconButton(
                tooltip: 'Delete material',
                onPressed: onDelete,
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.error,
                  size: 20,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MaterialItem {
  final Map<String, dynamic> data;
  final int materialId;
  final int? uploadedBy;
  final bool isOwnedByMe;
  final String title;
  final String type;
  final String source;
  final String date;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;

  factory _MaterialItem.fromMap(
    Map<String, dynamic> data, {
    required int currentStudentId,
  }) {
    final String role = (data['uploader_role'] ?? 'student')
        .toString()
        .trim()
        .toLowerCase();
    final dynamic rawUploader =
        data['uploaded_by'] ?? data['user_id'] ?? data['student_id'];
    final int? uploaderId = rawUploader != null
        ? int.tryParse(rawUploader.toString())
        : null;

    // Owned by logged-in student if IDs match, OR if role is 'student' when ID isn't returned
    final bool ownedByMe =
        role != 'teacher' &&
        (uploaderId != null
            ? uploaderId == currentStudentId
            : role == 'student');

    return _MaterialItem._(
      data: data,
      materialId: int.tryParse((data['material_id'] ?? 0).toString()) ?? 0,
      uploadedBy: uploaderId,
      isOwnedByMe: ownedByMe,
      title: data['title']?.toString() ?? 'Untitled material',
      type: (data['file_type']?.toString() ?? 'text').toUpperCase(),
      source: role,
      date: data['upload_date']?.toString() ?? '',
      icon: _iconFor(data['file_type']?.toString()),
      iconBg: AppColors.primaryLight,
      iconColor: AppColors.primary,
    );
  }

  _MaterialItem._({
    required this.data,
    required this.materialId,
    required this.uploadedBy,
    required this.isOwnedByMe,
    required this.title,
    required this.type,
    required this.source,
    required this.date,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
  });

  static IconData _iconFor(String? type) {
    switch (type?.toLowerCase()) {
      case 'image':
        return Icons.image_outlined;
      case 'audio':
        return Icons.graphic_eq_rounded;
      case 'pdf':
        return Icons.description_outlined;
      default:
        return Icons.insert_drive_file_outlined;
    }
  }
}
