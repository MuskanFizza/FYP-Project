import 'package:flutter/material.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/navigation/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/custom_top_app_bar.dart';
import '../../../../core/widgets/student_bottom_nav_bar.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _studyNotifications = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const CustomTopBar(title: 'Settings'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppConstants.screenPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Account, learning, and app preferences',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            _SectionCard(
              heading: 'Account & appearance',
              children: [
                ListTile(
                  leading: _IconBox(icon: Icons.person_outline, bg: AppColors.primaryLight, fg: AppColors.primary),
                  title: const Text('Account details', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  subtitle: const Text('2023-arid-1259@biit.edu.pk', style: TextStyle(fontSize: 12)),
                  trailing: const Icon(Icons.chevron_right, color: AppColors.textMuted),
                  onTap: () {Navigator.pop(context);
                        Navigator.pushNamed(context, AppRoutes.studentProfile);
                      },
                ),
                ListTile(
                  leading: _IconBox(icon: Icons.dark_mode_outlined, bg: AppColors.primaryLight, fg: AppColors.primary),
                  title: const Text('Theme', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  trailing: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('System', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primary)),
                      SizedBox(width: 4),
                      Icon(Icons.chevron_right, color: AppColors.textMuted),
                    ],
                  ),
                  onTap: () {},
                ),
              ],
            ),
            const SizedBox(height: 16),
            _SectionCard(
              heading: 'Notifications & Goals',
              children: [
                SwitchListTile(
                  secondary: _IconBox(icon: Icons.notifications_none_rounded, bg: AppColors.primaryLight, fg: AppColors.primary),
                  title: const Text('Study notifications', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  subtitle: const Text('Lessons, deadlines, and streaks', style: TextStyle(fontSize: 12)),
                  value: _studyNotifications,
                  activeColor: AppColors.primary,
                  onChanged: (val) => setState(() => _studyNotifications = val),
                ),
                ListTile(
                  leading: _IconBox(icon: Icons.track_changes_outlined, bg: Color(0xFFDCFCE7), fg: Color(0xFF16A34A)),
                  title: const Text('Weekly learning goal', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  trailing: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('5 hours', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primary)),
                      SizedBox(width: 4),
                      Icon(Icons.chevron_right, color: AppColors.textMuted),
                    ],
                  ),
                  onTap: () {},
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: ListTile(
                leading: _IconBox(icon: Icons.logout_rounded, bg: Color(0xFFFEE2E2), fg: Color(0xFFDC2626)),
                title: const Text(
                  'Log out',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFFDC2626)),
                ),
                trailing: const Icon(Icons.chevron_right, color: AppColors.textMuted),
                onTap: () {
                  Navigator.pushNamedAndRemoveUntil(
                    context,
                    AppRoutes.login,
                    (route) => false,
                  );
                },
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: StudentBottomNav(
        currentIndex: 0,
        onTap: (_) {},
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String heading;
  final List<Widget> children;

  const _SectionCard({required this.heading, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              heading,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

class _IconBox extends StatelessWidget {
  final IconData icon;
  final Color bg;
  final Color fg;

  const _IconBox({required this.icon, required this.bg, required this.fg});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Icon(icon, color: fg, size: 18),
    );
  }
}