import 'dart:convert';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'package:malka/core/constants/app_constants.dart';
import 'package:malka/core/data/user_session.dart';
import 'package:malka/core/navigation/app_routes.dart';
import 'package:malka/core/services/api_service.dart';
import 'package:malka/core/services/cached_material.dart';
import 'package:malka/core/services/last_opened_material.dart';
import 'package:malka/core/services/material_cache.dart';
import 'package:malka/core/theme/app_colors.dart';
import 'package:malka/core/widgets/custom_top_app_bar.dart';
import 'package:malka/core/widgets/student_bottom_nav_bar.dart';
import 'package:malka/core/utils/error_mapper.dart';
import 'package:malka/core/utils/snackbar_helper.dart';

class NotesViewerScreen extends StatefulWidget {
  final Map<String, dynamic>? materialData;

  const NotesViewerScreen({super.key, this.materialData});

  @override
  State<NotesViewerScreen> createState() => _NotesViewerScreenState();
}

class _NotesViewerScreenState extends State<NotesViewerScreen> {
  static const double _minZoom = 0.5;
  static const double _maxZoom = 2.5;
  static const double _zoomStep = 0.25;

  late PageController _pageController;
  final TransformationController _transformationController =
      TransformationController();

  bool _isInitialized = false;
  bool _isLoadingContent = false;
  bool _isGeneratingResources = false;
  bool _isAudioPlaying = false;
  String? _errorMessage;
  String? _resourceError;
  Uint8List? _fileBytes;
  final AudioPlayer _audioPlayer = AudioPlayer();
  late Map<String, dynamic> _resolvedMaterial;
  List<dynamic> _pages = [];
  List<Map<String, dynamic>> _topics = [];
  List<Map<String, dynamic>> _keypoints = [];

  int _currentPage = 1;
  double _zoomLevel = 1.0;
  bool _isFitPage = true;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      final routeArgs = ModalRoute.of(context)?.settings.arguments;
      final Map<String, dynamic>? incoming =
          widget.materialData ??
          (routeArgs is Map<String, dynamic>
              ? routeArgs
              : (routeArgs is Map
                    ? Map<String, dynamic>.from(routeArgs)
                    : null));

      _resolvedMaterial = Map<String, dynamic>.from(incoming ?? {});
      _isInitialized = true;
      _initializeDocumentAndResumePosition();
    }
  }

  Future<void> _initializeDocumentAndResumePosition() async {
    final int? materialId = (_resolvedMaterial['material_id'] as num?)?.toInt();
    final int? studentId = UserSession.instance.userId;

    setState(() {
      _isLoadingContent = true;
      _errorMessage = null;
    });
    try {
      CachedMaterial? cached;
      if (materialId != null) {
        cached = await MaterialCache.read(materialId);
      }

      if (cached != null) {
        _fileBytes = cached.bytes;
        _resolvedMaterial = {...cached.metadata, ..._resolvedMaterial};
      } else {
        if (materialId != null) {
          final detail = await ApiService.getMaterialDetail(
            materialId,
            studentId: studentId,
          );
          _resolvedMaterial = {..._resolvedMaterial, ...detail};
        }
        final downloadPath = (_resolvedMaterial['download_url'] ?? '')
            .toString();
        if (downloadPath.isEmpty) {
          throw const FormatException('The material file is unavailable.');
        }
        final response = await ApiService.downloadMaterial(downloadPath);
        _fileBytes = response.bodyBytes;
        final contentDisposition =
            response.headers['content-disposition'] ?? '';
        final filename = RegExp(
          r'filename="?([^";]+)"?',
          caseSensitive: false,
        ).firstMatch(contentDisposition)?.group(1);
        if (filename != null) _resolvedMaterial['file_name'] = filename;
        if (materialId != null) {
          await MaterialCache.write(materialId, _fileBytes!, _resolvedMaterial);
        }
      }

      final fileType = (_resolvedMaterial['file_type'] ?? '')
          .toString()
          .toLowerCase();
      final extension = (_resolvedMaterial['file_name'] ?? '')
          .toString()
          .toLowerCase();
      if (fileType == 'text' &&
          (_resolvedMaterial['extracted_text'] ?? '')
              .toString()
              .trim()
              .isEmpty &&
          (extension.endsWith('.txt') || extension.endsWith('.md'))) {
        _resolvedMaterial['extracted_text'] = utf8.decode(
          _fileBytes!,
          allowMalformed: true,
        );
      }
      if (fileType == 'text' && materialId != null) {
        final formattedContent = _resolvedMaterial['formatted_content'];
        if (formattedContent is! Map || formattedContent['pages'] is! List) {
          final content = await ApiService.getFormattedMaterialContent(
            materialId,
          );
          _resolvedMaterial = {
            ..._resolvedMaterial,
            'formatted_content': content,
          };
          await MaterialCache.write(materialId, _fileBytes!, _resolvedMaterial);
        }
      }
      _topics = List<Map<String, dynamic>>.from(
        (_resolvedMaterial['topics'] as List? ?? const []).map(
          (item) => Map<String, dynamic>.from(item as Map),
        ),
      );
      _keypoints = List<Map<String, dynamic>>.from(
        (_resolvedMaterial['keypoints'] as List? ?? const []).map(
          (item) => Map<String, dynamic>.from(item as Map),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = ErrorMapper.toUserMessage(error);
        _isLoadingContent = false;
      });
      return;
    }

    final builtPages = _buildDocumentPages(_resolvedMaterial);

    if (!mounted) return;

    _pageController.dispose();
    _pageController = PageController(initialPage: 0);

    setState(() {
      _pages = builtPages;
      _currentPage = 1;
      _isLoadingContent = false;
    });

    if (materialId != null && studentId != null) {
      try {
        await LastOpenedMaterial.write(studentId, _resolvedMaterial);
      } on Exception catch (error) {
        debugPrint('Failed to save last opened material: $error');
        if (mounted) {
          SnackbarHelper.showError(
            context,
            'Could not save this as your last opened material.',
          );
        }
      }
    }

    if (materialId != null) {
      await _loadStudyResources(materialId);
    }
  }

  Future<void> _loadStudyResources(int materialId) async {
    try {
      final resources = await Future.wait([
        ApiService.getMaterialTopics(materialId),
        ApiService.getMaterialKeypoints(materialId),
      ]);
      if (!mounted) return;
      setState(() {
        _topics = resources[0];
        _keypoints = resources[1];
        _resourceError = null;
      });
      await MaterialCache.write(materialId, _fileBytes!, {
        ..._resolvedMaterial,
        'topics': _topics,
        'keypoints': _keypoints,
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _resourceError = ErrorMapper.toUserMessage(error));
    }
  }

  Future<void> _generateResources() async {
    final materialId = (_resolvedMaterial['material_id'] as num?)?.toInt();
    if (materialId == null) return;
    setState(() {
      _isGeneratingResources = true;
      _resourceError = null;
    });
    try {
      await ApiService.generateMaterialResources(materialId);
      await _loadStudyResources(materialId);
    } catch (error) {
      if (mounted) {
        setState(() => _resourceError = ErrorMapper.toUserMessage(error));
      }
    } finally {
      if (mounted) setState(() => _isGeneratingResources = false);
    }
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    _pageController.dispose();
    _transformationController.dispose();
    super.dispose();
  }

  List<dynamic> _buildDocumentPages(Map<String, dynamic> mat) {
    final String rawText = (mat['extracted_text'] ?? '').toString().trim();
    final String title = (mat['title'] ?? 'Lecture Notes').toString();
    final String courseCode = (mat['course_code'] ?? '').toString();
    final String courseName = (mat['course_name'] ?? '').toString();
    final String fileType = (mat['file_type'] ?? 'PDF')
        .toString()
        .toUpperCase();
    final formattedContent = mat['formatted_content'];
    if (formattedContent is Map && formattedContent['pages'] is List) {
      final formattedPages = formattedContent['pages'] as List;
      return formattedPages.map((rawPage) {
        final page = Map<String, dynamic>.from(rawPage as Map);
        return <String, dynamic>{
          'page_number': page['page_number'] ?? 1,
          'title': title,
          'course_code': courseCode,
          'course_name': courseName,
          'file_type': fileType,
          'body': '',
          'blocks': page['blocks'] as List? ?? const [],
          'is_empty': (page['blocks'] as List? ?? const []).isEmpty,
        };
      }).toList();
    }
    // If backend returned explicit page array (e.g. `pages: ["...", "..."]`)
    if (mat['pages'] is List && (mat['pages'] as List).isNotEmpty) {
      final rawPages = mat['pages'] as List;
      return List.generate(rawPages.length, (i) {
        return <String, dynamic>{
          'page_number': i + 1,
          'title': title,
          'course_code': courseCode,
          'course_name': courseName,
          'file_type': fileType,
          'body': rawPages[i].toString(),
          'is_empty': false,
        };
      });
    }

    int declaredPages = ((mat['total_pages'] as num?)?.toInt() ?? 0).clamp(
      0,
      500,
    );

    // Split extracted_text by form-feed (`\f`) or double newlines into realistic pages
    final List<String> chunks = rawText.contains('\f')
        ? rawText
              .split('\f')
              .map((p) => p.trim())
              .where((p) => p.isNotEmpty)
              .toList()
        : rawText
              .split(RegExp(r'\n\s*\n'))
              .map((p) => p.trim())
              .where((p) => p.isNotEmpty)
              .toList();

    if (declaredPages <= 0) {
      declaredPages = chunks.isNotEmpty ? chunks.length : 1;
    }

    if (chunks.isEmpty) {
      return List.generate(
        declaredPages,
        (i) => <String, dynamic>{
          'page_number': i + 1,
          'title': title,
          'course_code': courseCode,
          'course_name': courseName,
          'file_type': fileType,
          'body': '',
          'is_empty': true,
        },
      );
    }

    // Distribute chunks evenly across `declaredPages` so every page shows distinct text
    return List.generate(declaredPages, (pageIdx) {
      String pageBody = '';
      if (chunks.isNotEmpty) {
        final int start = (pageIdx * chunks.length) ~/ declaredPages;
        final int end = ((pageIdx + 1) * chunks.length) ~/ declaredPages;
        final slice = chunks.sublist(
          start,
          end > start ? end : (start + 1).clamp(0, chunks.length),
        );
        pageBody = slice.join('\n\n');
      }

      return <String, dynamic>{
        'page_number': pageIdx + 1,
        'title': title,
        'course_code': courseCode,
        'course_name': courseName,
        'file_type': fileType,
        'body': pageBody,
        'is_empty': pageBody.isEmpty,
      };
    });
  }

  int get _totalPages => _pages.isEmpty ? 1 : _pages.length;

  void _applyZoom(double targetZoom) {
    final double clamped = double.parse(
      targetZoom.clamp(_minZoom, _maxZoom).toStringAsFixed(2),
    );
    setState(() {
      _zoomLevel = clamped;
      _isFitPage = (_zoomLevel - 1.0).abs() < 0.01;
      _transformationController.value = Matrix4.identity()..scale(_zoomLevel);
    });
  }

  void _zoomOut() => _applyZoom(_zoomLevel - _zoomStep);
  void _zoomIn() => _applyZoom(_zoomLevel + _zoomStep);
  void _resetFitPage() => _applyZoom(1.0);

  void _goToPreviousPage() {
    if (_currentPage <= 1) return;
    _pageController.previousPage(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  void _goToNextPage() {
    if (_currentPage >= _totalPages) return;
    _pageController.nextPage(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  void _onBottomNavTap(int index) {
    if (index == 1) return;
    switch (index) {
      case 0:
        Navigator.pushReplacementNamed(context, AppRoutes.studentDashboard);
        break;
      case 2:
        Navigator.pushReplacementNamed(context, AppRoutes.studentAiTutor);
        break;
      case 3:
        Navigator.pushReplacementNamed(context, AppRoutes.studentPractice);
        break;
      case 4:
        Navigator.pushReplacementNamed(context, AppRoutes.studentProgress);
        break;
    }
  }

  IconData _resolveFileTypeIcon(String fileType) {
    switch (fileType.toUpperCase()) {
      case 'NOTE':
      case 'IMAGE':
      case 'PNG':
      case 'JPG':
      case 'JPEG':
        return Icons.image_outlined;
      case 'AUDIO':
      case 'MP3':
      case 'WAV':
        return Icons.graphic_eq_rounded;
      default:
        return Icons.description_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final String documentTitle = (_resolvedMaterial['title'] ?? 'Lecture Notes')
        .toString();
    final String fileType = (_resolvedMaterial['file_type'] ?? 'PDF')
        .toString()
        .toUpperCase();
    final String centerZoomLabel = _isFitPage
        ? 'Fit page'
        : '${(_zoomLevel * 100).round()}%';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: CustomTopBar(title: documentTitle),
      body: _isLoadingContent
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            )
          : _errorMessage != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_errorMessage!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: _initializeDocumentAndResumePosition,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                _buildStudyResourcesPanel(),
                Expanded(
                  child: switch (fileType) {
                    'PDF' => SfPdfViewer.memory(_fileBytes!),
                    'IMAGE' => InteractiveViewer(
                      child: Center(
                        child: Image.memory(_fileBytes!, fit: BoxFit.contain),
                      ),
                    ),
                    'AUDIO' => _buildAudioViewer(),
                    _ => _buildTextViewer(fileType, centerZoomLabel),
                  },
                ),
              ],
            ),
      bottomNavigationBar: StudentBottomNav(
        currentIndex: 1,
        onTap: _onBottomNavTap,
      ),
    );
  }

  Widget _buildStudyResourcesPanel() {
    final materialId = (_resolvedMaterial['material_id'] as num?)?.toInt();
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: ExpansionTile(
        title: const Text('Topics and key points'),
        subtitle: Text(
          '${_topics.length} topics · ${_keypoints.length} key points',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          if (_resourceError != null) ...[
            Text(
              _resourceError!,
              style: const TextStyle(color: AppColors.error),
            ),
            TextButton(
              onPressed: materialId == null
                  ? null
                  : () => _loadStudyResources(materialId),
              child: const Text('Retry'),
            ),
          ],
          if (_topics.isNotEmpty) ...[
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Topics',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _topics
                    .map(
                      (topic) => Chip(
                        label: Text(topic['topic_name']?.toString() ?? ''),
                      ),
                    )
                    .toList(),
              ),
            ),
          ],
          if (_keypoints.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Key points',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            ..._keypoints.map(
              (point) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.check_circle_outline, size: 18),
                title: Text(point['content']?.toString() ?? ''),
              ),
            ),
          ],
          if (_topics.isEmpty && _keypoints.isEmpty && _resourceError == null)
            Column(
              children: [
                const Text('Study resources are not ready yet.'),
                TextButton(
                  onPressed: _isGeneratingResources || materialId == null
                      ? null
                      : _generateResources,
                  child: _isGeneratingResources
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Prepare topics and key points'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildAudioViewer() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.graphic_eq_rounded,
            size: 72,
            color: AppColors.primary,
          ),
          const SizedBox(height: 12),
          Text(_resolvedMaterial['title']?.toString() ?? 'Audio material'),
          const SizedBox(height: 12),
          IconButton.filled(
            onPressed: _toggleAudio,
            icon: Icon(_isAudioPlaying ? Icons.stop : Icons.play_arrow),
            tooltip: _isAudioPlaying ? 'Stop audio' : 'Play audio',
          ),
        ],
      ),
    );
  }

  Future<void> _toggleAudio() async {
    try {
      if (_isAudioPlaying) {
        await _audioPlayer.stop();
        if (mounted) setState(() => _isAudioPlaying = false);
      } else {
        await _audioPlayer.setSourceBytes(_fileBytes!);
        await _audioPlayer.resume();
        if (mounted) setState(() => _isAudioPlaying = true);
      }
    } catch (error) {
      if (mounted)
        SnackbarHelper.showError(context, ErrorMapper.toUserMessage(error));
    }
  }

  Widget _buildTextViewer(String fileType, String centerZoomLabel) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(
              top: BorderSide(color: AppColors.border, width: 1),
              bottom: BorderSide(color: AppColors.border, width: 1),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _resolveFileTypeIcon(fileType),
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    fileType,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  _buildZoomIconButton(
                    icon: Icons.remove_rounded,
                    enabled: _zoomLevel > _minZoom,
                    onTap: _zoomOut,
                    tooltip: 'Zoom out',
                  ),
                  InkWell(
                    onTap: _resetFitPage,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(centerZoomLabel),
                    ),
                  ),
                  _buildZoomIconButton(
                    icon: Icons.add_rounded,
                    enabled: _zoomLevel < _maxZoom,
                    onTap: _zoomIn,
                    tooltip: 'Zoom in',
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: PageView.builder(
            controller: _pageController,
            itemCount: _totalPages,
            onPageChanged: (pageIndex) =>
                setState(() => _currentPage = pageIndex + 1),
            itemBuilder: (context, index) {
              final pageData = _pages[index];
              return InteractiveViewer(
                transformationController: _transformationController,
                minScale: _minZoom,
                maxScale: _maxZoom,
                onInteractionEnd: (_) {
                  final currentScale = _transformationController.value
                      .getMaxScaleOnAxis();
                  setState(() {
                    _zoomLevel = double.parse(
                      currentScale.clamp(_minZoom, _maxZoom).toStringAsFixed(2),
                    );
                    _isFitPage = (_zoomLevel - 1.0).abs() < 0.01;
                  });
                },
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: _buildA4PageSheet(pageData),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Container(
          width: double.infinity,
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          color: AppColors.primaryDark,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: _currentPage > 1 ? _goToPreviousPage : null,
                icon: const Icon(Icons.chevron_left_rounded),
                color: Colors.white,
              ),
              Text(
                'Page $_currentPage of $_totalPages',
                style: const TextStyle(color: Colors.white),
              ),
              IconButton(
                onPressed: _currentPage < _totalPages ? _goToNextPage : null,
                icon: const Icon(Icons.chevron_right_rounded),
                color: Colors.white,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildZoomIconButton({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
    required String tooltip,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(
            icon,
            size: 20,
            color: enabled ? AppColors.primary : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildA4PageSheet(Map<String, dynamic> pageData) {
    final int pageNumber = pageData['page_number'] as int? ?? 1;
    final String title = (pageData['title'] ?? '').toString();
    final String courseCode = (pageData['course_code'] ?? '').toString();
    final String courseName = (pageData['course_name'] ?? '').toString();
    final String body = (pageData['body'] ?? '').toString();
    final List<dynamic> blocks = List<dynamic>.from(
      pageData['blocks'] as List? ?? const [],
    );
    final bool isEmpty = pageData['is_empty'] == true;

    return AspectRatio(
      aspectRatio: 1 / 1.32,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppConstants.cardRadius),
          border: Border.all(color: AppColors.border, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: isEmpty
            ? _buildEmptyPagePlaceholder(title, pageNumber)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          courseCode.isNotEmpty
                              ? '$courseCode${courseName.isNotEmpty ? ' · $courseName' : ''}'
                              : title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'P. $pageNumber',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Divider(height: 20, color: AppColors.border),

                  Expanded(
                    child: SingleChildScrollView(
                      child: blocks.isNotEmpty
                          ? _buildStructuredPageContent(blocks)
                          : body.isNotEmpty
                          ? _buildFormattedPageContent(body)
                          : const Text(
                              'Document loaded in-app. Use pagination controls below to navigate pages.',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                            ),
                    ),
                  ),

                  const Divider(height: 16, color: AppColors.borderLight),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'CurioCortex · In-App Document Reader',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 10,
                          color: AppColors.textMuted,
                        ),
                      ),
                      Text(
                        '$pageNumber / $_totalPages',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildFormattedPageContent(String body) {
    final lines = body.split('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: lines.map((line) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) return const SizedBox(height: 8);
        final bool isHeading = RegExp(r'^\d+\.\s').hasMatch(trimmed);
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            trimmed,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: isHeading ? 14 : 13,
              fontWeight: isHeading ? FontWeight.w700 : FontWeight.w400,
              height: 1.55,
              color: isHeading
                  ? AppColors.textPrimary
                  : AppColors.textSecondary,
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildStructuredPageContent(List<dynamic> blocks) {
    var orderedItem = 0;
    final children = <Widget>[];
    for (final rawBlock in blocks) {
      final block = Map<String, dynamic>.from(rawBlock as Map);
      if (block['type'] == 'section_break') {
        children.add(
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: AppColors.border),
          ),
        );
        continue;
      }
      if (block['type'] == 'table') {
        final rows = List<List<dynamic>>.from(
          (block['rows'] as List? ?? const []).map(
            (row) => List<dynamic>.from(row as List),
          ),
        );
        if (rows.isNotEmpty) {
          children.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Table(
                border: TableBorder.all(color: AppColors.border),
                children: rows.asMap().entries.map((rowEntry) {
                  final isHeader = rowEntry.key == 0;
                  return TableRow(
                    decoration: BoxDecoration(
                      color: isHeader
                          ? AppColors.primaryLight
                          : AppColors.surface,
                    ),
                    children: rowEntry.value.map((rawCell) {
                      final runs = List<Map<String, dynamic>>.from(
                        (rawCell as List).map(
                          (run) => Map<String, dynamic>.from(run as Map),
                        ),
                      );
                      return Padding(
                        padding: const EdgeInsets.all(8),
                        child: RichText(
                          text: TextSpan(
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: isHeader
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              fontSize: 12,
                            ),
                            children: runs.map(_runSpan).toList(),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                }).toList(),
              ),
            ),
          );
        }
        continue;
      }

      final runs = List<Map<String, dynamic>>.from(
        (block['runs'] as List? ?? const []).map(
          (run) => Map<String, dynamic>.from(run as Map),
        ),
      );
      final listType = block['list_type']?.toString();
      if (listType == 'number') {
        orderedItem++;
      } else if (listType != 'bullet') {
        orderedItem = 0;
      }
      final headingLevel = (block['heading_level'] as num?)?.toInt();
      final listLevel = (block['list_level'] as num?)?.toInt() ?? 0;
      final fontSize = switch (headingLevel) {
        1 => 21.0,
        2 => 18.0,
        3 => 16.0,
        _ => 13.0,
      };
      final text = RichText(
        text: TextSpan(
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: fontSize,
            height: 1.5,
            fontWeight: headingLevel == null
                ? FontWeight.w400
                : FontWeight.w700,
          ),
          children: runs.map(_runSpan).toList(),
        ),
      );
      if (listType == 'bullet' || listType == 'number') {
        children.add(
          Padding(
            padding: EdgeInsets.only(left: 14.0 + listLevel * 16, bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 22,
                  child: Text(
                    listType == 'bullet' ? '\u2022' : '$orderedItem.',
                    style: const TextStyle(color: AppColors.textPrimary),
                  ),
                ),
                Expanded(child: text),
              ],
            ),
          ),
        );
      } else {
        children.add(
          Padding(
            padding: EdgeInsets.only(
              top: headingLevel == null ? 0 : 8,
              bottom: 8,
            ),
            child: text,
          ),
        );
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  TextSpan _runSpan(Map<String, dynamic> run) {
    return TextSpan(
      text: run['text']?.toString() ?? '',
      style: TextStyle(
        fontWeight: run['bold'] == true ? FontWeight.w700 : null,
        fontStyle: run['italic'] == true ? FontStyle.italic : null,
      ),
    );
  }

  Widget _buildEmptyPagePlaceholder(String title, int pageNumber) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.description_outlined,
                color: AppColors.primary,
                size: 26,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Page $pageNumber of "$title"',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'No text content was extracted for this page yet.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12.5,
                height: 1.45,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
