import 'package:flutter/material.dart';

import '../../../../core/data/user_session.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/navigation/app_routes.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/custom_top_app_bar.dart';
import '../../../../core/widgets/student_bottom_nav_bar.dart';
import '../../../../core/utils/error_mapper.dart';
import '../../../../core/utils/snackbar_helper.dart';

class AiTutorScreen extends StatefulWidget {
  const AiTutorScreen({super.key});

  @override
  State<AiTutorScreen> createState() => _AiTutorScreenState();
}

class _AiTutorScreenState extends State<AiTutorScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<_ChatMessage> _messages = [];
  List<Map<String, dynamic>> _courses = [];
  int? _selectedAllocationId;
  bool _isLoadingCourses = true;
  bool _isSending = false;
  String? _courseError;

  @override
  void initState() {
    super.initState();
    _loadCourses();
  }

  Future<void> _loadCourses() async {
    final int? userId = UserSession.instance.userId;
    if (userId == null) {
      setState(() {
        _courseError = 'Student session is unavailable. Please sign in again.';
        _isLoadingCourses = false;
      });
      return;
    }
    try {
      final courses = await ApiService.getStudentCourses(userId);
      if (!mounted) return;
      setState(() {
        _courses = courses;
        _selectedAllocationId = courses.isEmpty
            ? null
            : courses.first['allocation_id'] as int;
        _isLoadingCourses = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _courseError = ErrorMapper.toUserMessage(error);
        _isLoadingCourses = false;
      });
    }
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    if (_isSending) return;
    final text = _inputController.text.trim();
    if (text.isEmpty) return;
    final int? userId = UserSession.instance.userId;
    final int? allocationId = _selectedAllocationId;
    if (userId == null || allocationId == null) {
      SnackbarHelper.showError(context, 'Select an enrolled course first.');
      return;
    }

    setState(() {
      _messages.add(_ChatMessage(text: text, isAi: false));
      _inputController.clear();
      _isSending = true;
    });

    try {
      final response = await ApiService.askAiTutor(
        userId: userId,
        allocationId: allocationId,
        question: text,
      );
      if (!mounted) return;
      setState(() {
        final sources = (response['sources'] as List? ?? const <dynamic>[])
            .map((source) {
              final item = Map<String, dynamic>.from(source as Map);
              return 'Material #${item['material_id']}, page ${item['page_number']}';
            })
            .toSet()
            .join(' · ');
        _messages.add(
          _ChatMessage(
            text: response['answer']?.toString() ?? '',
            isAi: true,
            citation: sources.isEmpty ? null : sources,
          ),
        );
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (error) {
      if (mounted) {
        SnackbarHelper.showError(context, error.toString());
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: CustomTopBar(
        title: 'AI Tutor',
        showBackButton: false,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: () =>
                  Navigator.pushNamed(context, AppRoutes.studentTutorHistory),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.history_rounded,
                      color: AppColors.primary,
                      size: 16,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'History',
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
          ],
        ),
      ),
      body: Column(
        children: [
          // Context selector
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.screenPadding,
              vertical: 8,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),

              child: Row(
                children: [
                  const Icon(
                    Icons.menu_book_outlined,
                    color: AppColors.primary,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _isLoadingCourses
                        ? const LinearProgressIndicator()
                        : _courseError != null
                        ? Text(_courseError!)
                        : DropdownButtonHideUnderline(
                            child: DropdownButton<int>(
                              value: _selectedAllocationId,
                              isDense: true,
                              isExpanded: true,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                              items: _courses
                                  .map(
                                    (course) => DropdownMenuItem<int>(
                                      value: course['allocation_id'] as int,
                                      child: Text(
                                        '${course['course_code']} · ${course['course_name']}',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (id) =>
                                  setState(() => _selectedAllocationId = id),
                            ),
                          ),
                  ),
                  const Icon(
                    Icons.keyboard_arrow_down,
                    color: AppColors.textMuted,
                    size: 18,
                  ),
                ],
              ),
            ),
          ),

          // Chat messages
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.screenPadding,
                vertical: 4,
              ),
              itemCount: _messages.length,
              itemBuilder: (context, i) {
                final msg = _messages[i];
                return _MessageBubble(message: msg);
              },
            ),
          ),

          // Suggested prompts row (only when last AI msg)
          if (_messages.isNotEmpty && _messages.last.isAi)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.screenPadding,
                vertical: 4,
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _SuggestedPrompt(
                      label: 'Explain with an example',
                      onTap: () {
                        _inputController.text = 'Give me an example of this';
                        _sendMessage();
                      },
                    ),
                    const SizedBox(width: 8),
                    _SuggestedPrompt(
                      label: 'Show the formula',
                      onTap: () {
                        _inputController.text = 'Show the mathematical formula';
                        _sendMessage();
                      },
                    ),
                    const SizedBox(width: 8),
                    _SuggestedPrompt(
                      label: 'Quiz me on this',
                      onTap: () {
                        Navigator.pushNamed(
                          context,
                          AppRoutes.studentQuizConfig,
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),

          // Input bar
          Container(
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  // Attachment icon
                  InkWell(
                    onTap: () {},
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.attach_file_rounded,
                        color: AppColors.primary,
                        size: 18,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      minLines: 1,
                      maxLines: 4,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Ask about your lecture material...',
                        hintStyle: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textMuted,
                        ),
                        filled: true,
                        fillColor: AppColors.background,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: _isSending ? null : _sendMessage,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.send_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: StudentBottomNav(
        currentIndex: 2,
        onTap: (i) {
          if (i == 0) {
            Navigator.pushReplacementNamed(context, AppRoutes.studentDashboard);
          } else if (i == 1) {
            Navigator.pushReplacementNamed(context, AppRoutes.studentMaterials);
          } else if (i == 3) {
            Navigator.pushReplacementNamed(context, AppRoutes.studentPractice,
            );
          } else if (i == 4) {
            Navigator.pushReplacementNamed(context, AppRoutes.studentProgress);
          }
        },
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final _ChatMessage message;

  const _MessageBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: message.isAi
            ? MainAxisAlignment.start
            : MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (message.isAi) ...[
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AppColors.heroCardBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.psychology_rounded,
                color: AppColors.aiCyan,
                size: 18,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: message.isAi ? AppColors.surface : AppColors.primary,
                borderRadius: BorderRadius.circular(14).copyWith(
                  bottomLeft: message.isAi
                      ? const Radius.circular(2)
                      : const Radius.circular(14),
                  bottomRight: message.isAi
                      ? const Radius.circular(14)
                      : const Radius.circular(2),
                ),
                border: message.isAi
                    ? Border.all(color: AppColors.border)
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message.text,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      color: message.isAi
                          ? AppColors.textPrimary
                          : Colors.white,
                    ),
                  ),
                  if (message.citation != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.link_rounded,
                            color: AppColors.primary,
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              message.citation!,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SuggestedPrompt extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _SuggestedPrompt({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.primary.withOpacity(0.4)),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }
}

class _ChatMessage {
  final String text;
  final bool isAi;
  final String? citation;

  const _ChatMessage({required this.text, required this.isAi, this.citation});
}
