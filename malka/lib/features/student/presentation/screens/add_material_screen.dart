import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../core/data/user_session.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/custom_top_app_bar.dart';
import '../../../../core/widgets/primary_button.dart';
import '../../../../core/utils/error_mapper.dart';
import '../../../../core/utils/snackbar_helper.dart';

class AddMaterialScreen extends StatefulWidget {
  final Map<String, dynamic>? initialArgs;

  const AddMaterialScreen({super.key, this.initialArgs});

  @override
  State<AddMaterialScreen> createState() => _AddMaterialScreenState();
}

class _AddMaterialScreenState extends State<AddMaterialScreen> {
  int _selectedTypeIndex = 0;
  bool _isOnlyMe = true;
  int? _selectedAllocationId;
  PlatformFile? _selectedFile;
  Uint8List? _selectedFileBytes;
  int? _selectedFileSize;
  bool _isLoadingCourses = true;
  bool _isUploading = false;
  String? _coursesError;
  List<Map<String, dynamic>> _courses = [];
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _weekNoController = TextEditingController();

  static const List<Map<String, dynamic>> _types = [
    {'label': 'Document', 'icon': Icons.description_outlined},
    {'label': 'Image', 'icon': Icons.image_outlined},
    {'label': 'Handwritten', 'icon': Icons.crop_free_rounded},
    {'label': 'Voice', 'icon': Icons.mic_none_rounded},
    {'label': 'Text', 'icon': Icons.edit_note_rounded},
  ];

  @override
  void initState() {
    super.initState();
    _loadCourses();
  }

  Future<void> _loadCourses() async {
    final int? studentId = UserSession.instance.userId;
    if (studentId == null) {
      setState(() {
        _coursesError = ErrorMapper.authenticationMessage;
        _isLoadingCourses = false;
      });
      return;
    }

    try {
      setState(() {
        _isLoadingCourses = true;
        _coursesError = null;
      });
      final List<Map<String, dynamic>> courses =
          await ApiService.getStudentCourses(studentId);
      if (!mounted) return;
      final String? courseCode = widget.initialArgs?['course_code'] as String?;
      final int? requestedAllocation =
          widget.initialArgs?['allocation_id'] as int?;
      final selectedCourse = courses.firstWhere(
        (course) => course['course_code'] == courseCode,
        orElse: () => courses.isNotEmpty ? courses.first : <String, dynamic>{},
      );
      setState(() {
        _courses = courses;
        _selectedAllocationId =
            courses.any(
              (course) => course['allocation_id'] == requestedAllocation,
            )
            ? requestedAllocation
            : selectedCourse.isEmpty
            ? null
            : selectedCourse['allocation_id'] as int;
        _isLoadingCourses = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _coursesError = ErrorMapper.toUserMessage(error);
        _isLoadingCourses = false;
      });
    }
  }

  Future<void> _pickFile() async {
    try {
      const List<List<String>> extensionsByType = [
        ['pdf', 'docx', 'pptx'],
        ['png', 'jpg', 'jpeg', 'webp', 'bmp'],
        ['png', 'jpg', 'jpeg', 'webp', 'bmp'],
        ['mp3', 'wav', 'm4a', 'ogg', 'aac'],
        ['txt', 'md'],
      ];
      final PlatformFile? file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: extensionsByType[_selectedTypeIndex],
      );
      if (file == null) return;
      final Uint8List fileBytes = await file.readAsBytes();
      final int fileSize = fileBytes.length;
      setState(() {
        _selectedFile = file;
        _selectedFileBytes = fileBytes;
        _selectedFileSize = fileSize;
        if (_titleController.text.trim().isEmpty) {
          _titleController.text = file.name;
        }
      });
    } catch (error) {
      if (mounted) SnackbarHelper.showError(context, error.toString());
    }
  }

  Future<void> _uploadMaterial() async {
    final int? studentId = UserSession.instance.userId;
    final PlatformFile? file = _selectedFile;
    if (studentId == null || _selectedAllocationId == null) {
      SnackbarHelper.showError(context, 'Select an enrolled course first.');
      return;
    }
    if (file == null || _selectedFileBytes == null) {
      SnackbarHelper.showError(context, 'Choose a file to upload.');
      return;
    }
    if (_titleController.text.trim().isEmpty) {
      SnackbarHelper.showError(context, 'Enter a material title.');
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
      await ApiService.uploadMaterial(
        allocationId: _selectedAllocationId!,
        uploadedBy: studentId,
        title: _titleController.text,
        fileBytes: _selectedFileBytes!,
        fileName: file.name,
        fileType: fileType,
        requestPublic: !_isOnlyMe,
        weekNo: weekNo,
      );
      if (!mounted) return;
      SnackbarHelper.showSuccess(context, 'Material uploaded successfully.');
      Navigator.pop(context);
    } catch (error) {
      if (mounted) SnackbarHelper.showError(context, error.toString());
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _weekNoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const CustomTopBar(title: 'Add Material'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppConstants.screenPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isLoadingCourses) const LinearProgressIndicator(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(_types.length, (index) {
                final item = _types[index];
                final selected = index == _selectedTypeIndex;
                return GestureDetector(
                  onTap: () => setState(() => _selectedTypeIndex = index),
                  child: Column(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.primary
                              : AppColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? AppColors.primary
                                : AppColors.border,
                          ),
                        ),
                        child: Icon(
                          item['icon'] as IconData,
                          color: selected ? Colors.white : AppColors.textMuted,
                          size: 22,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item['label'] as String,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: selected
                              ? AppColors.primary
                              : AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.primaryLight.withOpacity(0.55),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.primary.withOpacity(0.5)),
              ),
              child: InkWell(
                onTap: _pickFile,
                borderRadius: BorderRadius.circular(12),
                child: Column(
                  children: [
                    Icon(
                      Icons.cloud_upload_outlined,
                      color: AppColors.primary,
                      size: 32,
                    ),
                    SizedBox(height: 12),
                    Text(
                      _selectedFile?.name ?? 'Choose a file to upload',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Up to 50 MB · scanned pages supported',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    SizedBox(height: 10),
                    Text(
                      _selectedFile == null
                          ? 'Tap here to browse your files'
                          : '${((_selectedFileSize ?? 0) / (1024 * 1024)).toStringAsFixed(1)} MB',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Subject',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: _selectedAllocationId,
                  isExpanded: true,
                  icon: const Icon(
                    Icons.keyboard_arrow_down,
                    color: AppColors.textMuted,
                  ),
                  hint: Text(
                    _isLoadingCourses ? 'Loading courses...' : 'Select course',
                  ),
                  items: _courses
                      .map(
                        (course) => DropdownMenuItem<int>(
                          value: course['allocation_id'] as int,
                          child: Row(
                            children: [
                              const Icon(
                                Icons.menu_book_outlined,
                                color: AppColors.primary,
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${course['course_code']} · ${course['course_name']} · ${course['section_name']}',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _selectedAllocationId = value);
                    }
                  },
                ),
              ),
            ),
            if (_coursesError != null) ...[
              const SizedBox(height: 8),
              Text(
                _coursesError!,
                style: const TextStyle(color: AppColors.error),
              ),
              TextButton(onPressed: _loadCourses, child: const Text('Retry')),
            ] else if (!_isLoadingCourses && _courses.isEmpty) ...[
              const SizedBox(height: 8),
              const Text('No enrolled courses are available yet.'),
              TextButton(onPressed: _loadCourses, child: const Text('Retry')),
            ],
            const SizedBox(height: 16),
            const Text(
              'Material title',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _titleController,
              decoration: InputDecoration(
                filled: true,
                fillColor: AppColors.surface,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.primary),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Lecture Week (Optional)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _weekNoController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                filled: true,
                fillColor: AppColors.surface,
                hintText: 'Week 1-16',
                helperText: 'Leave blank to auto-detect from your file name or slides (e.g., Week 5)',
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.primary),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Visibility',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _isOnlyMe = true),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _isOnlyMe
                                  ? AppColors.primary
                                  : AppColors.background,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.lock_outline,
                                  size: 16,
                                  color: _isOnlyMe
                                      ? Colors.white
                                      : AppColors.textSecondary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Only me',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: _isOnlyMe
                                        ? Colors.white
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _isOnlyMe = false),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: !_isOnlyMe
                                  ? AppColors.primary
                                  : AppColors.background,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.public,
                                  size: 16,
                                  color: !_isOnlyMe
                                      ? Colors.white
                                      : AppColors.textSecondary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Public',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: !_isOnlyMe
                                        ? Colors.white
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Only me keeps your upload private. Public uploads must be approved by the teacher first and can be accessed by others in this course.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            PrimaryButton(
              text: _isUploading ? 'Uploading...' : 'Upload',
              onPressed: _isUploading ? () {} : _uploadMaterial,
            ),
            if (_isUploading) ...[
              const SizedBox(height: 14),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
    );
  }
}
