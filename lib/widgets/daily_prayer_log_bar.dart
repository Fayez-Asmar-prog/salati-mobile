import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/prayer_log_service.dart';

/// شريط سجل الصلوات اليومي المدمج (خصوصية محلية 100% على الجهاز فقط)
class DailyPrayerLogBar extends StatelessWidget {
  final PrayerLogSummary summary;
  final ValueChanged<String> onTogglePrayer;

  const DailyPrayerLogBar({
    super.key,
    required this.summary,
    required this.onTogglePrayer,
  });

  @override
  Widget build(BuildContext context) {
    final weeklyRatio =
        (summary.weeklyCompleted / summary.weeklyTotal).clamp(0.0, 1.0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF0A172B).withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.task_alt_rounded,
                color: Colors.amberAccent,
                size: 16,
              ),
              const SizedBox(width: 6),
              const Text(
                'سجل صلواتي اليوم',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              Text(
                '${summary.weeklyCompleted} / ${summary.weeklyTotal} هذا الأسبوع',
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: PrayerLogService.prayerNames.map((name) {
              final done = summary.todayStatus[name] == true;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onTogglePrayer(name);
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: done
                                ? const Color(0xFF1B5E20)
                                : Colors.white.withValues(alpha: 0.06),
                            border: Border.all(
                              color: done
                                  ? Colors.greenAccent
                                  : Colors.white.withValues(alpha: 0.2),
                              width: done ? 1.8 : 1,
                            ),
                            boxShadow: done
                                ? [
                                    BoxShadow(
                                      color: Colors.greenAccent
                                          .withValues(alpha: 0.25),
                                      blurRadius: 8,
                                    ),
                                  ]
                                : null,
                          ),
                          child: Icon(
                            done
                                ? Icons.check_rounded
                                : Icons.circle_outlined,
                            color: done ? Colors.white : Colors.white38,
                            size: done ? 20 : 16,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          name,
                          style: TextStyle(
                            color: done ? Colors.greenAccent : Colors.white70,
                            fontSize: 11,
                            fontWeight:
                                done ? FontWeight.bold : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: weeklyRatio,
              minHeight: 5,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
              valueColor: const AlwaysStoppedAnimation<Color>(
                Colors.greenAccent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
