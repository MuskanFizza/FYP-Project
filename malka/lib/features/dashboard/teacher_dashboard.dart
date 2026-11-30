import 'package:flutter/material.dart';
import 'package:malka/core/widgets/teacher_bottom_nav_bar.dart';

import '../../core/constants/app_constants.dart';
import '../../core/data/user_session.dart';
import '../../core/navigation/app_routes.dart';
import '../../core/services/api_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/error_mapper.dart';
import '../../core/widgets/custom_search_bar.dart';

//import '../../core/widgets/teacher_bottom_nav.dart';

class TeacherDashboardScreen extends StatefulWidget {
  const TeacherDashboardScreen({super.key});

  @override
  State<TeacherDashboardScreen> createState() => _TeacherDashboardScreenState();
}

class _TeacherDashboardScreenState extends State<TeacherDashboardScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  bool _isLoadingAllocations = true;
  String? _allocationsError;
  List<Map<String, dynamic>> _liveAllocations = [];
  int _pendingReviewCount = 0;

  @override
  void initState() {
    super.initState();
    _fetchLiveAllocations();
  }

  Future<void> _fetchLiveAllocations() async {
    setState(() {
      _isLoadingAllocations = true;
      _allocationsError = null;
    });

    final teacherId = UserSession.instance.userId;
    if (teacherId == null) {
      setState(() {
        _allocationsError =
            'Teacher session is unavailable. Please sign in again.';
        _isLoadingAllocations = false;
      });
      return;
    }

    try {
      final allocations = await ApiService.getTeacherAllocations(teacherId);
      final pendingReviews = await ApiService.getPendingReviews(teacherId);
      if (!mounted) return;
      setState(() {
        _liveAllocations = allocations;
        _pendingReviewCount = pendingReviews.length;
        _isLoadingAllocations = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _allocationsError = ErrorMapper.toUserMessage(e);
        _isLoadingAllocations = false;
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onBottomNavTap(int index) {
    if (index == 0) return;
    switch (index) {
      case 1:
        Navigator.pushReplacementNamed(context, AppRoutes.teacherTopicTracker);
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
    final String teacherName = UserSession.instance.fullName;

    final Map<int, Map<String, dynamic>> grouped = {};
    for (final alloc in _liveAllocations) {
      final cId = alloc['course_id'] as int;
      if (!grouped.containsKey(cId)) {
        grouped[cId] = {
          'course_id': cId,
          'course_code': alloc['course_code'] as String? ?? '',
          'course_name': alloc['course_name'] as String? ?? '',
          'sections': <Map<String, dynamic>>[],
        };
      }
      (grouped[cId]!['sections'] as List<Map<String, dynamic>>).add(alloc);
    }
    final List<Map<String, dynamic>> effectiveCourses = grouped.values.toList();
    final int totalAllocationsCount = _liveAllocations.length;
    final int totalMaterials = _liveAllocations.fold<int>(
      0,
      (total, allocation) =>
          total + ((allocation['materials_count'] as num?)?.toInt() ?? 0),
    );

    final filteredCourses = effectiveCourses.where((course) {
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      final code = (course['course_code'] as String? ?? '').toLowerCase();
      final shortName = (course['short_name'] as String? ?? '').toLowerCase();
      final name = (course['course_name'] as String? ?? '').toLowerCase();
      return code.contains(q) || shortName.contains(q) || name.contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppConstants.screenPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Brand Header + Account Preview Switcher + Notification Bell
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Image.asset(
                      AppConstants.appLogo,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.auto_awesome,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),

                  const SizedBox(width: 8),
                  const Text(
                    'CurioCortex',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                  const Spacer(),
                  const SizedBox(width: 4),
                  IconButton(
                    onPressed: () => Navigator.pushNamed(
                      context,
                      AppRoutes.teacherNotifications,
                    ),
                    icon: const Icon(
                      Icons.notifications_none_rounded,
                      color: AppColors.textPrimary,
                      size: 24,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Greeting
              Text(
                'Welcome, ${teacherName.isNotEmpty ? teacherName : 'Teacher'}',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),

              // Current Semester Row + Fall 2026 Pill
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Assigned sections',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '$totalAllocationsCount',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${effectiveCourses.length} assigned ${effectiveCourses.length == 1 ? 'course' : 'courses'} · $totalMaterials learning materials',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 16),

              // Search Bar
              CustomSearchBar(
                controller: _searchController,
                hintText: 'Search course title or code',
                onChanged: (val) => setState(() => _searchQuery = val),
              ),
              const SizedBox(height: 20),

              // Assigned Courses Header
              const Text(
                'Assigned courses',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${effectiveCourses.length} ${effectiveCourses.length == 1 ? 'course' : 'courses'} • $totalAllocationsCount ${totalAllocationsCount == 1 ? 'allocation' : 'allocations'}',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 14),

              // Dynamic Course Cards List
              if (_isLoadingAllocations)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AppColors.primary,
                          ),
                        ),
                        SizedBox(height: 10),
                        Text(
                          'Loading assigned courses & sections...',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else if (_allocationsError != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: Color(0xFFDC2626),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _allocationsError!,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFFDC2626),
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _fetchLiveAllocations,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              else if (filteredCourses.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _searchQuery.isEmpty
                              ? 'No teaching allocations available.'
                              : 'No matching assigned courses found.',
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.textMuted,
                          ),
                        ),
                        TextButton(
                          onPressed: _fetchLiveAllocations,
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
                  itemCount: filteredCourses.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 14),
                  itemBuilder: (context, index) {
                    final course = filteredCourses[index];
                    final sections = List<Map<String, dynamic>>.from(
                      course['sections'] as List,
                    );
                    final firstAlloc = sections.first;

                    // Build section list string (e.g., "GC 3 A | GC 3 C | GC 3 F")
                    final String sectionsLine = sections
                        .map((s) => s['section_name'] as String)
                        .join(' | ');

                    // Build taught percentage summary pill
                    final String progressBadge = sections.length == 1
                        ? '${firstAlloc['taught_percentage'] ?? 0}% syllabus taught'
                        : sections
                                  .map(
                                    (s) =>
                                        '${s['section_name']}: ${s['taught_percentage'] ?? 0}%',
                                  )
                                  .join(' • ') +
                              ' taught';

                    return InkWell(
                      onTap: () {
                        Navigator.pushNamed(
                          context,
                          AppRoutes.teacherTopicTracker,
                          arguments: firstAlloc,
                        );
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border, width: 1),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    course['course_code'] as String,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    course['course_name'] as String,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  RichText(
                                    text: TextSpan(
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 13,
                                        color: AppColors.textMuted,
                                      ),
                                      children: [
                                        TextSpan(
                                          text: sectionsLine,
                                          style: const TextStyle(
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryLight,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      progressBadge,
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.textMuted,
                              size: 24,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),

              const SizedBox(height: 18),

              // Student Public Sharing Request Quick Banner -> TeacherReviewUploadScreen
              if (_pendingReviewCount > 0)
                InkWell(
                  onTap: () => Navigator.pushNamed(
                    context,
                    AppRoutes.teacherReviewUpload,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.approval_outlined,
                            color: Color(0xFFB45309),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$_pendingReviewCount Student Public Upload${_pendingReviewCount == 1 ? '' : 's'} Pending',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Tap to review & approve for RAG indexing',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 12,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 15,
                          color: Color(0xFFB45309),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
      bottomNavigationBar: TeacherBottomNav(
        currentIndex: 0,
        onTap: _onBottomNavTap,
      ),
    );
  }
}

// import 'package:flutter/material.dart';
// import '../../core/constants/app_constants.dart';
// import '../../core/navigation/app_routes.dart';
// import '../../core/theme/app_colors.dart';
// import '../../core/widgets/teacher_bottom_nav_bar.dart';

// class TeacherDashboardScreen extends StatefulWidget {
//   const TeacherDashboardScreen({super.key});

//   @override
//   State<TeacherDashboardScreen> createState() => _TeacherDashboardScreenState();
// }

// class _TeacherDashboardScreenState extends State<TeacherDashboardScreen> {
//   int _navIndex = 0;

//   void _onNavTap(int index) {
//     if (index == _navIndex) return;
//     setState(() => _navIndex = index);

//     switch (index) {
//       case 0:
//         // Dashboard
//         break;
//       case 1:
//         Navigator.pushNamed(context, AppRoutes.teacherTopicTracker);
//         break;
//       case 2:
//         Navigator.pushNamed(context, AppRoutes.teacherUploadMaterial);
//         break;
//       case 3:
//         Navigator.pushNamed(context, AppRoutes.teacherProfile);
//         break;
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: AppColors.background,
//       body: SafeArea(
//         child: SingleChildScrollView(
//           padding: const EdgeInsets.symmetric(
//             horizontal: AppConstants.screenPadding,
//             vertical: 12,
//           ),
//           child: Column(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               // 1. Top Header (Logo + Brand + Notification)
//               Row(
//                 children: [
//                   Container(
//                     width: 36,
//                     height: 36,
//                     decoration: BoxDecoration(
//                       color: AppColors.primary,
//                       borderRadius: BorderRadius.circular(10),
//                     ),
//                     clipBehavior: Clip.antiAlias,
//                     child: Image.asset(
//                       AppConstants.appLogo,
//                       fit: BoxFit.cover,
//                       errorBuilder: (_, __, ___) => const Icon(
//                         Icons.auto_awesome,
//                         color: Colors.white,
//                         size: 20,
//                       ),
//                     ),
//                   ),
//               /*  ],
//               ),

//               Row(
//                 children: [
//                   const Icon(
//                     Icons.school_outlined,
//                     color: AppColors.primary,
//                     size: 26,
//                   ),
//                   const SizedBox(width: 8),
//                   Text(
//                     'CurioCortex',
//                     style: TextStyle(
//                       fontSize: 18,
//                       fontWeight: FontWeight.w700,
//                       color: AppColors.primary,
//                     ),
//                   ),

//                   */
//                   const Spacer(),
//                   InkWell(
//                     onTap: () {
//                       Navigator.pushNamed(context, AppRoutes.teacherNotifications);
//                     },
//                     borderRadius: BorderRadius.circular(12),
//                     child: Container(
//                       width: 42,
//                       height: 42,
//                       decoration: BoxDecoration(
//                         color: AppColors.surface,
//                         borderRadius: BorderRadius.circular(12),
//                         border: Border.all(color: AppColors.border),
//                       ),
//                       child: const Icon(
//                         Icons.notifications_none_rounded,
//                         color: AppColors.textPrimary,
//                         size: 22,
//                       ),
//                     ),
//                   ),
//                 ],
//               ),
//               const SizedBox(height: 18),

//               // 2. Greeting
//               const Text(
//                 'Welcome, Dr. Sadaf',
//                 style: TextStyle(
//                   fontSize: 24,
//                   fontWeight: FontWeight.w700,
//                   color: AppColors.textPrimary,
//                 ),
//               ),
//               const SizedBox(height: 6),

//               // 3. Current Semester Info Card
//               Row(
//                 mainAxisAlignment: MainAxisAlignment.spaceBetween,
//                 children: [
//                   const Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       Text(
//                         'Current semester',
//                         style: TextStyle(
//                           fontSize: 15,
//                           fontWeight: FontWeight.w700,
//                           color: AppColors.textPrimary,
//                         ),
//                       ),
//                       SizedBox(height: 2),
//                       Text(
//                         '4 enrolled courses · 79 learning materials',
//                         style: TextStyle(
//                           fontSize: 12,
//                           color: AppColors.textMuted,
//                         ),
//                       ),
//                     ],
//                   ),
//                   Container(
//                     padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
//                     decoration: BoxDecoration(
//                       color: AppColors.primaryLight,
//                       borderRadius: BorderRadius.circular(20),
//                     ),
//                     child: const Text(
//                       'Fall 2026',
//                       style: TextStyle(
//                         fontSize: 11,
//                         fontWeight: FontWeight.w700,
//                         color: AppColors.primary,
//                       ),
//                     ),
//                   ),
//                 ],
//               ),
//               const SizedBox(height: 16),

//               // 4. Search Bar
//               Container(
//                 height: 48,
//                 padding: const EdgeInsets.symmetric(horizontal: 14),
//                 decoration: BoxDecoration(
//                   color: AppColors.surface,
//                   borderRadius: BorderRadius.circular(14),
//                   border: Border.all(color: AppColors.border),
//                 ),
//                 child: const Row(
//                   children: [
//                     Icon(Icons.search, color: AppColors.textMuted, size: 22),
//                     SizedBox(width: 10),
//                     Text(
//                       'Search course title or code',
//                       style: TextStyle(
//                         fontSize: 14,
//                         color: AppColors.textMuted,
//                         fontWeight: FontWeight.w400,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//               const SizedBox(height: 20),

//               // 5. Assigned Courses Header
//               const Text(
//                 'Assigned courses',
//                 style: TextStyle(
//                   fontSize: 16,
//                   fontWeight: FontWeight.w700,
//                   color: AppColors.textPrimary,
//                 ),
//               ),
//               const SizedBox(height: 2),
//               const Text(
//                 '3 courses • 4 allocations',
//                 style: TextStyle(
//                   fontSize: 12,
//                   color: AppColors.textMuted,
//                 ),
//               ),
//               const SizedBox(height: 14),

//               // Course 1: ANN & DL
//               _buildCourseCard(
//                 title: 'CS301 • ANN & DL',
//                 subtitle: 'Artificial Neural Networks & Deep Learning',
//                 details: 'Semester 5: Section A | Section B',
//                 tag: 'A: 75% • B: 70% taught',
//                 onTap: () {
//                   Navigator.pushNamed(context, AppRoutes.teacherTopicTracker);
//                 },
//               ),
//               const SizedBox(height: 12),

//               // Course 2: ML
//               _buildCourseCard(
//                 title: 'CS302 • ML',
//                 subtitle: 'Machine Learning',
//                 details: 'Semester 4: Section A',
//                 tag: '60% syllabus taught',
//                 onTap: () {
//                   Navigator.pushNamed(context, AppRoutes.teacherTopicTracker);
//                 },
//               ),
//               const SizedBox(height: 12),

//               // Course 3: CV
//               _buildCourseCard(
//                 title: 'CS303 • CV',
//                 subtitle: 'Computer Vision',
//                 details: 'Semester 6: Section B',
//                 tag: '80% syllabus taught',
//                 onTap: () {
//                   Navigator.pushNamed(context, AppRoutes.teacherTopicTracker);
//                 },
//               ),
//               const SizedBox(height: 16),
//             ],
//           ),
//         ),
//       ),
//       bottomNavigationBar: TeacherBottomNav(
//         currentIndex: _navIndex,
//         onTap: _onNavTap,
//       ),
//     );
//   }

//   Widget _buildCourseCard({
//     required String title,
//     required String subtitle,
//     required String details,
//     required String tag,
//     required VoidCallback onTap,
//   }) {
//     return InkWell(
//       onTap: onTap,
//       borderRadius: BorderRadius.circular(16),
//       child: Container(
//         width: double.infinity,
//         padding: const EdgeInsets.all(16),
//         decoration: BoxDecoration(
//           color: AppColors.surface,
//           borderRadius: BorderRadius.circular(16),
//           border: Border.all(color: AppColors.border),
//         ),
//         child: Row(
//           children: [
//             Expanded(
//               child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   Text(
//                     title,
//                     style: const TextStyle(
//                       fontSize: 14.5,
//                       fontWeight: FontWeight.w700,
//                       color: AppColors.textPrimary,
//                     ),
//                   ),
//                   const SizedBox(height: 3),
//                   Text(
//                     subtitle,
//                     style: const TextStyle(
//                       fontSize: 13,
//                       fontWeight: FontWeight.w500,
//                       color: AppColors.textSecondary,
//                     ),
//                   ),
//                   const SizedBox(height: 6),
//                   Text(
//                     details,
//                     style: const TextStyle(
//                       fontSize: 11.5,
//                       color: AppColors.textMuted,
//                     ),
//                   ),
//                   const SizedBox(height: 8),
//                   Container(
//                     padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
//                     decoration: BoxDecoration(
//                       color: AppColors.primaryLight,
//                       borderRadius: BorderRadius.circular(6),
//                     ),
//                     child: Text(
//                       tag,
//                       style: const TextStyle(
//                         fontSize: 11,
//                         fontWeight: FontWeight.w600,
//                         color: AppColors.primary,
//                       ),
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//             const Icon(
//               Icons.chevron_right,
//               color: AppColors.textMuted,
//               size: 22,
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }
