import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/data/user_session.dart';
import '../../../../core/navigation/app_routes.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/error_mapper.dart';
import '../../../../core/utils/snackbar_helper.dart';
import '../../../../core/widgets/custom_top_app_bar.dart';
import '../../../../core/widgets/teacher_bottom_nav_bar.dart';

class TeacherNotificationsScreen extends StatefulWidget {
  const TeacherNotificationsScreen({super.key});

  @override
  State<TeacherNotificationsScreen> createState() =>
      _TeacherNotificationsScreenState();
}

class _TeacherNotificationsScreenState
    extends State<TeacherNotificationsScreen> {
  bool _isLoading = true;
  bool _showUnreadOnly = false;
  String? _error;
  List<Map<String, dynamic>> _notifications = [];

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    final userId = UserSession.instance.userId;
    if (userId == null) {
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
      final notifications = await ApiService.getNotifications(userId);
      if (!mounted) return;
      setState(() {
        _notifications = notifications;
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

  int get _unreadCount =>
      _notifications.where((item) => item['is_read'] != true).length;

  Future<void> _markAllRead() async {
    final unread = _notifications
        .where((item) => item['is_read'] != true)
        .toList();
    try {
      for (final item in unread) {
        final id = (item['notification_id'] as num?)?.toInt();
        if (id != null) await ApiService.markNotificationRead(id);
      }
      if (!mounted) return;
      setState(() {
        for (final item in _notifications) {
          item['is_read'] = true;
        }
      });
      SnackbarHelper.showSuccess(context, 'All notifications marked as read.');
    } catch (error) {
      if (mounted)
        SnackbarHelper.showError(context, ErrorMapper.toUserMessage(error));
    }
  }

  Future<void> _markRead(Map<String, dynamic> item) async {
    if (item['is_read'] == true) return;
    final id = (item['notification_id'] as num?)?.toInt();
    if (id == null) return;
    try {
      await ApiService.markNotificationRead(id);
      if (mounted) setState(() => item['is_read'] = true);
    } catch (error) {
      if (mounted)
        SnackbarHelper.showError(context, ErrorMapper.toUserMessage(error));
    }
  }

  void _onBottomNavTap(int index) {
    switch (index) {
      case 0:
        Navigator.pushReplacementNamed(context, AppRoutes.teacherDashboard);
        break;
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

  String _formatDate(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '';
    final local = date.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final visible = _showUnreadOnly
        ? _notifications.where((item) => item['is_read'] != true).toList()
        : _notifications;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const CustomTopBar(title: 'Notifications'),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  TextButton(
                    onPressed: _loadNotifications,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            )
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(AppConstants.screenPadding),
                children: [
                  Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: !_showUnreadOnly,
                        onSelected: (_) =>
                            setState(() => _showUnreadOnly = false),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text('Unread ($_unreadCount)'),
                        selected: _showUnreadOnly,
                        onSelected: (_) =>
                            setState(() => _showUnreadOnly = true),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: _unreadCount > 0 ? _markAllRead : null,
                        child: const Text('Mark all read'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (visible.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('No notifications yet.'),
                            TextButton(
                              onPressed: _loadNotifications,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ...visible.map(
                      (item) => Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          onTap: () => _markRead(item),
                          leading: Icon(
                            item['is_read'] == true
                                ? Icons.notifications_none
                                : Icons.notifications_active_outlined,
                            color: item['is_read'] == true
                                ? AppColors.textMuted
                                : AppColors.primary,
                          ),
                          title: Text(
                            item['message']?.toString() ??
                                'You have a new notification.',
                          ),
                          subtitle: Text(_formatDate(item['created_at'])),
                          trailing: item['is_read'] == true
                              ? null
                              : const Icon(
                                  Icons.circle,
                                  size: 9,
                                  color: AppColors.primary,
                                ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
      bottomNavigationBar: TeacherBottomNav(
        currentIndex: 0,
        onTap: _onBottomNavTap,
      ),
    );
  }
}
