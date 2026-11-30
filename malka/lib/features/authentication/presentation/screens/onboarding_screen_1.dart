import 'package:flutter/material.dart';
import 'onboarding_screen.dart';

/// Alias widget to maintain backward compatibility with any previous imports.
class OnboardingScreen1 extends StatelessWidget {
  final VoidCallback? onNavigateToLogin;

  const OnboardingScreen1({super.key, this.onNavigateToLogin});

  @override
  Widget build(BuildContext context) {
    return OnboardingScreen(onNavigateToLogin: onNavigateToLogin);
  }
}
