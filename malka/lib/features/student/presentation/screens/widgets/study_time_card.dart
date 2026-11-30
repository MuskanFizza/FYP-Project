import 'package:flutter/material.dart';
import 'package:malka/core/services/study_timer_service.dart';

class StudyTimeCard extends StatelessWidget {
  final StudyTimerService timerService;

  const StudyTimeCard({super.key, required this.timerService});


  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: timerService,
      builder: (context, _) {
        final goalSeconds = timerService.goalSeconds;
        final remainingMins = ((goalSeconds - timerService.todaySeconds) / 60)
            .ceil()
            .clamp(0, 50);

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'TODAY\'S STUDY TIME',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey,
                      letterSpacing: 0.5,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: timerService.goalMet
                          ? Colors.green.withOpacity(0.12)
                          : Colors.orange.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.local_fire_department,
                          size: 16,
                          color: timerService.goalMet ? Colors.green : Colors.orange,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${timerService.currentStreak}d streak',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: timerService.goalMet ? Colors.green : Colors.orange,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                timerService.formattedLiveTime,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: timerService.dailyGoalProgress,
                  minHeight: 8,
                  backgroundColor: Colors.grey.shade200,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    timerService.goalMet ? Colors.green : const Color(0xFF2B2D7F),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                timerService.goalMet
                    ? 'Daily ${goalSeconds ~/ 60}-min streak goal achieved!'
                    : '$remainingMins min left to keep your streak alive',
                style: TextStyle(
                  fontSize: 12,
                  color: timerService.goalMet ? Colors.green.shade700 : Colors.grey.shade600,
                ),
              ),
              if (timerService.lastSyncError != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        timerService.lastSyncError!,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.red.shade700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: timerService.syncNow,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}