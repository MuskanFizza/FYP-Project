import 'package:flutter/material.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/navigation/app_routes.dart';
import '../../../../core/theme/app_colors.dart';

class OnboardingScreen extends StatefulWidget {
  final VoidCallback? onNavigateToLogin;

  const OnboardingScreen({super.key, this.onNavigateToLogin});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentIndex = 0;

  static const List<_OnboardingSlideData> _slides = [
    // Slide 1: Screen 02 - Any Format
    _OnboardingSlideData(
      imagePath: AppConstants.onboarding1,
      badgeText: 'ANY FORMAT',
      headlinePrefix: 'Bring ',
      headlineHighlight: 'every way',
      headlineSuffix: ' you learn',
      subtitle:
          'Upload lecture PDFs, screenshots, handwritten notes, recordings, or quick text. CurioCortex turns them into one searchable study library.',
      featurePills: [
        _FeaturePill(
          icon: Icons.description_outlined,
          label: 'Lecture PDFs & slides',
        ),
        _FeaturePill(
          icon: Icons.document_scanner_outlined,
          label: 'Handwriting & diagrams',
        ),
        _FeaturePill(
          icon: Icons.graphic_eq_rounded,
          label: 'Recorded explanations',
        ),
      ],
    ),

    // Slide 2: Screen 03 - Grounded Intelligence
    _OnboardingSlideData(
      imagePath: AppConstants.onboarding2,
      badgeText: 'GROUNDED INTELLIGENCE',
      headlinePrefix: 'Answers you can ',
      headlineHighlight: 'trust',
      headlineSuffix: '',
      subtitle:
          'Ask questions in your own words. Every explanation is grounded in your uploaded courses, with page-level citations you can open instantly.',
      featurePills: [
        _FeaturePill(
          icon: Icons.chat_bubble_outline_rounded,
          label: 'Cited AI tutoring',
        ),
        _FeaturePill(
          icon: Icons.notes_rounded,
          label: 'Exam-ready summaries',
        ),
        _FeaturePill(
          icon: Icons.layers_outlined,
          label: 'Quizzes & flashcards',
        ),
      ],
    ),

    // Slide 3: Screen 04 - Study Smarter
    _OnboardingSlideData(
      imagePath: AppConstants.onboarding3,
      badgeText: 'STUDY SMARTER',
      headlinePrefix: 'Revision that ',
      headlineHighlight: 'adapts',
      headlineSuffix: ' to you',
      subtitle:
          'See strong and weak topics, track quiz trends, and get a focused revision plan that changes as your understanding grows.',
      featurePills: [
        _FeaturePill(
          icon: Icons.trending_up_rounded,
          label: 'Weekly progress signals',
        ),
        _FeaturePill(
          icon: Icons.track_changes_outlined,
          label: 'Weak-topic revision',
        ),
        _FeaturePill(
          icon: Icons.calendar_today_outlined,
          label: 'Personalized study plan',
        ),
      ],
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToLogin() {
    if (widget.onNavigateToLogin != null) {
      widget.onNavigateToLogin!();
    } else {
      Navigator.pushReplacementNamed(context, AppRoutes.login);
    }
  }

  void _onNext() {
    if (_currentIndex < _slides.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeInOut,
      );
    } else {
      _goToLogin();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isLast = _currentIndex == _slides.length - 1;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // 1. Top Header Bar: Logo + Brand + Skip
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Row(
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
                  const SizedBox(width: 10),
                  const Text(
                    'CurioCortex',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _goToLogin,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.textSecondary,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                    child: const Text(
                      'Skip',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // 2. Swipeable Slide Content
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _slides.length,
                onPageChanged: (index) {
                  setState(() => _currentIndex = index);
                },
                itemBuilder: (context, index) {
                  return _buildSlideContent(_slides[index]);
                },
              ),
            ),

            // 3. Bottom Controls: Indicators + Action Button
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Indicators
                  Row(
                    children: List.generate(_slides.length, (i) {
                      final bool active = i == _currentIndex;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.only(right: 6),
                        width: active ? 24 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: active ? AppColors.primary : const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 20),

                  // Action Button
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _onNext,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (isLast) ...[
                            const Icon(Icons.arrow_forward_rounded, size: 18),
                            const SizedBox(width: 8),
                          ],
                          Text(
                            isLast ? 'Continue to sign in' : 'Next',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlideContent(_OnboardingSlideData slide) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),

          // Hero Image Card with Badge and Frosted Pills
          ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: SizedBox(
              height: 380,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    slide.imagePath,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return Container(
                        color: AppColors.primaryLight,
                        child: const Center(
                          child: Icon(
                            Icons.image_outlined,
                            size: 56,
                            color: AppColors.primary,
                          ),
                        ),
                      );
                    },
                  ),

                  // Subtle dark gradient overlay at bottom so pills stand out cleanly
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withOpacity(0.08),
                            Colors.black.withOpacity(0.35),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Top-left Feature Badge
                  Positioned(
                    top: 16,
                    left: 16,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.06),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Text(
                        slide.badgeText,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                          color: Color(0xFF0284C7),
                        ),
                      ),
                    ),
                  ),

                  // Bottom Frosted Feature Pills
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: 14,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: slide.featurePills.map((pill) {
                        return Container(
                          margin: const EdgeInsets.only(top: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.92),
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.04),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Icon(pill.icon, size: 18, color: AppColors.primary),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  pill.label,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 22),

          // Headline with Highlight
          RichText(
            text: TextSpan(
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 26,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
                height: 1.25,
              ),
              children: [
                TextSpan(text: slide.headlinePrefix),
                TextSpan(
                  text: slide.headlineHighlight,
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextSpan(text: slide.headlineSuffix),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Subtitle description
          Text(
            slide.subtitle,
            style: const TextStyle(
              fontSize: 14,
              height: 1.5,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _OnboardingSlideData {
  final String imagePath;
  final String badgeText;
  final String headlinePrefix;
  final String headlineHighlight;
  final String headlineSuffix;
  final String subtitle;
  final List<_FeaturePill> featurePills;

  const _OnboardingSlideData({
    required this.imagePath,
    required this.badgeText,
    required this.headlinePrefix,
    required this.headlineHighlight,
    required this.headlineSuffix,
    required this.subtitle,
    required this.featurePills,
  });
}

class _FeaturePill {
  final IconData icon;
  final String label;

  const _FeaturePill({
    required this.icon,
    required this.label,
  });
}
