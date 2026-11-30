import 'dart:async';

import 'package:flutter/widgets.dart';

import 'api_service.dart';
import '../utils/error_mapper.dart';

class StudyTimerService extends ChangeNotifier with WidgetsBindingObserver {
  static final StudyTimerService instance = StudyTimerService();

  int? _studentId;

  int goalSeconds = 900; // 15 minutes in seconds

  Timer? _ticker;
  int _todaySeconds = 0;
  int _unsyncedSeconds = 0;
  int _currentStreak = 0;
  bool _goalMet = false;
  String? _lastSyncError;
  DateTime _activeDate = DateTime.now();
  bool _isSyncing = false;

  StudyTimerService();

  int get todaySeconds => _todaySeconds;
  int get currentStreak => _currentStreak;
  bool get goalMet => _goalMet;
  String? get lastSyncError => _lastSyncError;

  /// Progress toward the 15-minute (900s) daily streak requirement (0.0 to 1.0)
  double get dailyGoalProgress =>
      goalSeconds <= 0 ? 0 : (_todaySeconds / goalSeconds).clamp(0.0, 1.0);

  /// Formatted HH:MM:SS string for the Student Dashboard Time Management card
  String get formattedLiveTime {
    final hours = _todaySeconds ~/ 3600;
    final minutes = (_todaySeconds % 3600) ~/ 60;
    final seconds = _todaySeconds % 60;
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  /// Call right after student login
  Future<void> startTracking(int studentId) async {
    _studentId = studentId;
    _activeDate = DateTime.now();
    WidgetsBinding.instance.addObserver(this);

    // Fetch initial today_seconds and streak from DB
    await _syncWithBackend(forceZeroDelta: true);
    _startTicker();
  }

  /// Call on student logout
  Future<void> stopTracking() async {
    _ticker?.cancel();
    await _syncWithBackend();
    WidgetsBinding.instance.removeObserver(this);
    _studentId = null;
  }

  Future<void> syncNow() => _syncWithBackend();

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) async {
      final now = DateTime.now();

      // Handle midnight rollover if app stays open past 12:00 AM
      if (now.year != _activeDate.year ||
          now.month != _activeDate.month ||
          now.day != _activeDate.day) {
        await _syncWithBackend(); // Flush yesterday's remaining seconds
        _activeDate = now;
        _todaySeconds = 0;
        _unsyncedSeconds = 0;
        _goalMet = false;
        await _syncWithBackend(
          forceZeroDelta: true,
        ); // Re-evaluate streak for new day
      }

      _todaySeconds++;
      _unsyncedSeconds++;
      if (_todaySeconds >= goalSeconds) {
        _goalMet = true;
      }
      notifyListeners();

      // Batch sync to SQL Server every 30 seconds of active usage
      if (_unsyncedSeconds >= 30) {
        await _syncWithBackend();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_studentId == null) return;

    if (state == AppLifecycleState.resumed) {
      _startTicker();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _ticker?.cancel();
      _syncWithBackend(); // Persist immediately before app suspends
    }
  }

  Future<void> _syncWithBackend({bool forceZeroDelta = false}) async {
    if (_studentId == null || _isSyncing) return;
    final delta = forceZeroDelta ? 0 : _unsyncedSeconds;
    if (!forceZeroDelta && delta == 0) return;

    _isSyncing = true;
    _unsyncedSeconds = 0;

    try {
      final data = await ApiService.syncStudyTime(
        studentId: _studentId!,
        addedSeconds: delta,
      );

      final serverSeconds = (data['today_seconds'] as num?)?.toInt();
      if (serverSeconds != null &&
          serverSeconds + _unsyncedSeconds >= _todaySeconds) {
        _todaySeconds = serverSeconds + _unsyncedSeconds;
      }
      final goal = (data['goal_seconds'] ?? data['daily_goal_seconds']) as num?;
      if (goal != null && goal.toInt() > 0) goalSeconds = goal.toInt();
      _goalMet = data['goal_met'] as bool? ?? _todaySeconds >= goalSeconds;
      _currentStreak =
          (data['current_streak'] as num?)?.toInt() ?? _currentStreak;
      _lastSyncError = null;
      notifyListeners();
    } catch (error) {
      _unsyncedSeconds += delta;
      _lastSyncError = ErrorMapper.toUserMessage(error);
      notifyListeners();
    } finally {
      _isSyncing = false;
    }
  }
}
