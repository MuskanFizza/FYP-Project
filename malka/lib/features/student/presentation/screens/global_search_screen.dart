import 'package:flutter/material.dart';
import 'package:malka/core/data/user_session.dart';
import 'package:malka/core/constants/app_constants.dart';
import 'package:malka/core/navigation/app_routes.dart';
import 'package:malka/core/services/api_service.dart';
import 'package:malka/core/theme/app_colors.dart';
import 'package:malka/core/widgets/custom_top_app_bar.dart';
import 'package:malka/core/utils/error_mapper.dart';

class GlobalSearchScreen extends StatefulWidget {
  final String? initialQuery;

  const GlobalSearchScreen({super.key, this.initialQuery});

  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  late final TextEditingController _searchController;
  final FocusNode _searchFocusNode = FocusNode();

  final List<String> _recentSearches = [];
  List<Map<String, dynamic>> _allMaterials = [];
  List<Map<String, dynamic>> _filteredResults = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.initialQuery ?? '');
    _loadMaterials();
    if (_searchController.text.trim().isNotEmpty) {
      _filterMaterials(_searchController.text);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    setState(() {
      _filterMaterials(query);
    });
  }

  void _filterMaterials(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      _filteredResults = [];
      return;
    }

    _filteredResults = _allMaterials.where((item) {
      final title = (item['title'] as String? ?? '').toLowerCase();
      final courseCode = (item['course_code'] as String? ?? '').toLowerCase();
      final courseName = (item['course_name'] as String? ?? '').toLowerCase();
      final topicNames = (item['topic_names'] as List<String>? ?? const []).map(
        (name) => name.toLowerCase(),
      );

      return title.contains(q) ||
          courseCode.contains(q) ||
          courseName.contains(q) ||
          topicNames.any((name) => name.contains(q));
    }).toList();
  }

  Future<void> _loadMaterials() async {
    final studentId = UserSession.instance.userId;
    if (studentId == null) {
      setState(() {
        _error = 'Your session expired. Please sign in again.';
        _isLoading = false;
      });
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final response = await ApiService.getStudentPracticeHistory(studentId);
      final materials = List<Map<String, dynamic>>.from(
        (response['materials'] as List?) ?? const [],
      );
      if (!mounted) return;
      setState(() {
        _allMaterials = materials;
        _isLoading = false;
        _filterMaterials(_searchController.text);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = ErrorMapper.toUserMessage(error);
        _isLoading = false;
      });
    }
  }

  void _selectRecentSearch(String term) {
    _searchController.text = term;
    _searchController.selection = TextSelection.fromPosition(
      TextPosition(offset: term.length),
    );
    _onSearchChanged(term);
  }

  void _clearSearchInput() {
    _searchController.clear();
    _onSearchChanged('');
  }

  void _clearRecentSearches() {
    setState(() {
      _recentSearches.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool isQueryEmpty = _searchController.text.trim().isEmpty;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const CustomTopBar(title: 'Search'),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  TextButton(
                    onPressed: _loadMaterials,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            )
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppConstants.screenPadding,
                  vertical: AppConstants.spacingMd,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Focused Search Input Bar
                    _buildSearchInputBar(),
                    const SizedBox(height: AppConstants.spacingMd),

                    // Dynamic State Switch: Recent Searches vs Live Search Results
                    if (isQueryEmpty)
                      _allMaterials.isEmpty
                          ? _buildNoMaterialsState()
                          : _buildRecentSearchesCard()
                    else
                      _buildSearchResultsCard(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildSearchInputBar() {
    return TextField(
      controller: _searchController,
      focusNode: _searchFocusNode,
      autofocus: true,
      onChanged: _onSearchChanged,
      onSubmitted: (query) {
        final term = query.trim();
        if (term.isEmpty) return;
        setState(() {
          _recentSearches.remove(term);
          _recentSearches.insert(0, term);
        });
      },
      style: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: AppColors.textPrimary,
      ),
      decoration: InputDecoration(
        hintText: 'Search courses, materials, and topics',
        hintStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: AppColors.textMuted,
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: AppColors.primary,
          size: 22,
        ),
        suffixIcon: IconButton(
          onPressed: _clearSearchInput,
          icon: const Icon(
            Icons.close_rounded,
            color: AppColors.textMuted,
            size: 20,
          ),
        ),
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppConstants.cardRadius),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppConstants.cardRadius),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
      ),
    );
  }

  Widget _buildNoMaterialsState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('No study materials or courses found yet.'),
          TextButton(onPressed: _loadMaterials, child: const Text('Retry')),
        ],
      ),
    );
  }

  /// State A: Recent Searches Card (2. Global search — Active.png)
  Widget _buildRecentSearchesCard() {
    return Container(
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Recent searches',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              if (_recentSearches.isNotEmpty)
                GestureDetector(
                  onTap: _clearRecentSearches,
                  child: const Text(
                    'Clear',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (_recentSearches.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Text(
                  'No recent searches',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _recentSearches.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final queryText = _recentSearches[index];
                return InkWell(
                  onTap: () => _selectRecentSearch(queryText),
                  borderRadius: BorderRadius.circular(10),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.history_rounded,
                          color: AppColors.primary,
                          size: 19,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          queryText,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.north_east_rounded,
                        color: AppColors.primary,
                        size: 18,
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  /// State B: Filtered Search Results Card (2a. Global search — Results.png)
  Widget _buildSearchResultsCard() {
    return Container(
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Lecture materials · ${_filteredResults.length}',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              if (_filteredResults.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    Navigator.pushNamed(context, AppRoutes.studentMaterials);
                  },
                  child: const Text(
                    'See all',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (_filteredResults.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Column(
                  children: [
                    const Text(
                      'No matching materials found.',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: AppColors.textMuted,
                      ),
                    ),
                    TextButton(
                      onPressed: _loadMaterials,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _filteredResults.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (context, index) {
                final item = _filteredResults[index];
                final String fileType = (item['file_type'] as String? ?? 'pdf')
                    .toUpperCase();
                final bool isNoteOrDiagram = fileType == 'IMAGE';

                final Color badgeColor = isNoteOrDiagram
                    ? AppColors.aiAccent
                    : AppColors.primary;
                final Color iconBgColor = isNoteOrDiagram
                    ? const Color(0xFFE0F2FE)
                    : AppColors.primaryLight;

                final String subtitleText = isNoteOrDiagram
                    ? 'Image · ${item['course_name'] ?? ''}'
                    : '${item['course_code'] ?? ''} · ${item['course_name'] ?? ''}';

                return InkWell(
                  onTap: () {
                    Navigator.pushNamed(
                      context,
                      AppRoutes.studentNotesViewer,
                      arguments: item,
                    );
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: iconBgColor,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          isNoteOrDiagram
                              ? Icons.image_outlined
                              : Icons.description_outlined,
                          color: badgeColor,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item['title'] as String? ?? 'Untitled Material',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              subtitleText,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                color: AppColors.textMuted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        fileType,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: badgeColor,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: badgeColor,
                        size: 20,
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
