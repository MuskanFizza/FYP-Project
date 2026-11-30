import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/navigation/app_routes.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/error_mapper.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../core/widgets/custom_top_app_bar.dart';
import '../../../../core/widgets/student_bottom_nav_bar.dart';

class FlashcardStudyScreen extends StatefulWidget {
  final Map<String, dynamic>? deckData;

  const FlashcardStudyScreen({super.key, this.deckData});

  @override
  State<FlashcardStudyScreen> createState() => _FlashcardStudyScreenState();
}

class _FlashcardStudyScreenState extends State<FlashcardStudyScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flipController;
  late final Animation<double> _flipAnimation;

  bool _isInitialized = false;
  bool _isGeneratingNew = false;
  Map<String, dynamic> _deckMetadata = {};
  late String _lectureSubtitle;
  late List<Map<String, dynamic>> _flashcards;

  int _currentIndex = 0;
  bool _isFront = true;
  final Set<int> _viewedIndices = {0};

  @override
  void initState() {
    super.initState();
    _flipController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _flipAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _flipController, curve: Curves.easeInOutCubic),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      final routeArgs = ModalRoute.of(context)?.settings.arguments;
      final Map<String, dynamic>? resolvedArgs =
          widget.deckData ??
          (routeArgs is Map<String, dynamic>
              ? routeArgs
              : (routeArgs is Map
                    ? Map<String, dynamic>.from(routeArgs)
                    : null));

      _buildDeckFromAttributes(resolvedArgs);
      _isInitialized = true;
    }
  }

  @override
  void dispose() {
    _flipController.dispose();
    super.dispose();
  }

  void _buildDeckFromAttributes(Map<String, dynamic>? args) {
    _deckMetadata = args ?? <String, dynamic>{};
    _lectureSubtitle = args?['title']?.toString() ?? 'Flashcards';
    final cards = args?['flashcards'];
    _flashcards = cards is List
        ? cards.map((card) {
            final Map<String, dynamic> item = Map<String, dynamic>.from(
              card as Map,
            );
            return <String, dynamic>{
              ...item,
              'front_text':
                  item['front']?.toString() ??
                  item['front_text']?.toString() ??
                  item['text_statement']?.toString() ??
                  '',
              'back_formula':
                  item['back']?.toString() ??
                  item['back_formula']?.toString() ??
                  item['answer']?.toString() ??
                  '',
              'category':
                  item['category']?.toString() ??
                  item['topic_name']?.toString() ??
                  'Study material',
              'back_explanation': item['back_explanation']?.toString() ?? '',
            };
          }).toList()
        : [];
  }

  Future<void> _generateNewDeck() async {
    final materialId = (_deckMetadata['material_id'] as num?)?.toInt();
    if (materialId == null) return;
    final categories = (_deckMetadata['categories'] as List? ?? const [])
        .map((category) => category.toString())
        .toList();
    setState(() => _isGeneratingNew = true);
    try {
      final cards = await ApiService.generateFlashcards(
        materialId: materialId,
        count:
            (_deckMetadata['card_count'] as num?)?.toInt() ??
            _flashcards.length,
        categories: categories,
        forceRegenerate: true,
      );
      if (!mounted || cards.isEmpty) return;
      setState(() {
        _deckMetadata = {..._deckMetadata, 'flashcards': cards};
        _flashcards = cards.map(_normalizeCard).toList();
        _currentIndex = 0;
        _viewedIndices
          ..clear()
          ..add(0);
        _resetToFront();
      });
    } catch (error) {
      if (mounted) {
        SnackbarHelper.showError(context, ErrorMapper.toUserMessage(error));
      }
    } finally {
      if (mounted) setState(() => _isGeneratingNew = false);
    }
  }

  Map<String, dynamic> _normalizeCard(Map<String, dynamic> item) => {
    ...item,
    'front_text':
        item['front']?.toString() ??
        item['front_text']?.toString() ??
        item['text_statement']?.toString() ??
        '',
    'back_formula':
        item['back']?.toString() ??
        item['back_formula']?.toString() ??
        item['answer']?.toString() ??
        '',
    'category':
        item['category']?.toString() ??
        item['topic_name']?.toString() ??
        'Study material',
    'back_explanation': item['back_explanation']?.toString() ?? '',
  };

  bool get _allCardsViewed =>
      _viewedIndices.length >= _flashcards.length &&
      _currentIndex == _flashcards.length - 1;

  void _flipCard() {
    if (_flipController.isAnimating) return;
    if (_isFront) {
      _flipController.forward();
    } else {
      _flipController.reverse();
    }
    setState(() {
      _isFront = !_isFront;
    });
  }

  void _resetToFront() {
    _flipController.reset();
    _isFront = true;
  }

  void _goToPrevious() {
    if (_currentIndex <= 0) return;
    setState(() {
      _currentIndex--;
      _viewedIndices.add(_currentIndex);
      _resetToFront();
    });
  }

  void _goToNext() {
    if (_currentIndex < _flashcards.length - 1) {
      setState(() {
        _currentIndex++;
        _viewedIndices.add(_currentIndex);
        _resetToFront();
      });
    } else {
      SnackbarHelper.showSuccess(
        context,
        'Completed all ${_flashcards.length} flashcards!',
      );
    }
  }

  void _restartReview() {
    setState(() {
      _currentIndex = 0;
      _viewedIndices
        ..clear()
        ..add(0);
      _resetToFront();
    });
    SnackbarHelper.showSuccess(
      context,
      'Restarting flashcard deck from Card 1',
    );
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
    if (_flashcards.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('No flashcards were generated.')),
      );
    }
    final Map<String, dynamic> currentCard = _flashcards[_currentIndex];
    final double progress = (_currentIndex + 1) / _flashcards.length;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const CustomTopBar(title: 'Study flashcards'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.screenPadding,
            vertical: 6,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Dynamic Lecture Subtitle
              Padding(
                padding: const EdgeInsets.only(left: 54, bottom: 16),
                child: Text(
                  _lectureSubtitle,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _isGeneratingNew ? null : _generateNewDeck,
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
              const SizedBox(height: 12),

              // Card Progress Indicator
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'CARD ${_currentIndex + 1} OF ${_flashcards.length}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4,
                      color: AppColors.primary,
                    ),
                  ),
                  Flexible(
                    child: Text(
                      currentCard['category']?.toString() ?? '',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: AppColors.primaryLight,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // 3D Animated Tap-to-Flip Flashcard
              GestureDetector(
                onTap: _flipCard,
                child: AnimatedBuilder(
                  animation: _flipAnimation,
                  builder: (context, child) {
                    final double angle = _flipAnimation.value * math.pi;
                    final bool showFrontFace = angle <= (math.pi / 2);

                    return Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.001)
                        ..rotateY(angle),
                      child: showFrontFace
                          ? _buildFrontCardFace(currentCard)
                          : Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.identity()..rotateY(math.pi),
                              child: _buildBackCardFace(currentCard),
                            ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),

              // Previous / Next Navigation Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildNavButton(
                    label: 'Previous',
                    icon: Icons.arrow_back_rounded,
                    iconFirst: true,
                    isEnabled: _currentIndex > 0,
                    onTap: _goToPrevious,
                  ),
                  _buildNavButton(
                    label: _currentIndex == _flashcards.length - 1
                        ? 'Finish'
                        : 'Next',
                    icon: Icons.arrow_forward_rounded,
                    iconFirst: false,
                    isEnabled: true,
                    onTap: _goToNext,
                  ),
                ],
              ),

              // "Review again" ONLY visible when all flashcards have been viewed (last card reached)
              if (_allCardsViewed) ...[
                const SizedBox(height: 24),
                InkWell(
                  onTap: _restartReview,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.refresh_rounded,
                          color: AppColors.error,
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Review again',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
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

  Widget _buildFrontCardFace(Map<String, dynamic> card) {
    final String frontText = card['front_text']?.toString() ?? '';
    final String category = card['category']?.toString() ?? '';

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 360),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primary, width: 1.5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.flip_camera_android_outlined,
                  size: 14,
                  color: AppColors.primary,
                ),
                SizedBox(width: 6),
                Text(
                  'FRONT · TAP TO FLIP',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              frontText,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w600,
                height: 1.38,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              category,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBackCardFace(Map<String, dynamic> card) {
    final String backFormula = card['back_formula']?.toString() ?? '';
    final String backExplanation = card['back_explanation']?.toString() ?? '';
    final String citationSource =
        card['citation_source']?.toString() ?? 'Lecture Notes';
    final int pageNumber = (card['page_number'] as num?)?.toInt() ?? 1;

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 360),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.success, width: 1.5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.visibility_outlined,
                  size: 14,
                  color: AppColors.success,
                ),
                SizedBox(width: 6),
                Text(
                  'BACK · TAP TO FLIP BACK',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: AppColors.success,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Column(
              children: [
                if (backFormula.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      backFormula,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                Text(
                  backExplanation,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    height: 1.5,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.format_quote_rounded,
                  size: 15,
                  color: AppColors.textMuted,
                ),
                const SizedBox(width: 6),
                Text(
                  '$citationSource · p. $pageNumber',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavButton({
    required String label,
    required IconData icon,
    required bool iconFirst,
    required bool isEnabled,
    required VoidCallback onTap,
  }) {
    final Color activeColor = isEnabled
        ? AppColors.primary
        : AppColors.textMuted;

    return InkWell(
      onTap: isEnabled ? onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (iconFirst) ...[
              Icon(icon, size: 18, color: activeColor),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: activeColor,
              ),
            ),
            if (!iconFirst) ...[
              const SizedBox(width: 8),
              Icon(icon, size: 18, color: activeColor),
            ],
          ],
        ),
      ),
    );
  }
}
