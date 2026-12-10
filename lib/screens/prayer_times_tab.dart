import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/adhkar_data.dart';
import '../models/app_settings.dart';
import '../services/hijri_helper.dart';
import '../services/prayer_calculator.dart';
import '../services/prayer_log_service.dart';
import '../widgets/daily_prayer_log_bar.dart';
import '../widgets/prayer_atmosphere_badge.dart';
import '../widgets/share_card_sheet.dart';

/// تبويب المواقيت الرئيسي (البطاقة العليا + سجل الصلوات اليومي + بطاقة اليوم + قائمة المواقيت)
class PrayerTimesTab extends StatelessWidget {
  final DateTime now;
  final AppSettingsData settings;
  final Map<String, DateTime> todayTimes;
  final DateTime tomorrowFajr;
  final bool usingOfficialApiTimes;
  final PrayerLogSummary prayerLogSummary;
  final ValueChanged<String> onTogglePrayerLog;

  const PrayerTimesTab({
    super.key,
    required this.now,
    required this.settings,
    required this.todayTimes,
    required this.tomorrowFajr,
    required this.usingOfficialApiTimes,
    required this.prayerLogSummary,
    required this.onTogglePrayerLog,
  });

  @override
  Widget build(BuildContext context) {
    const mainPrayers = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];

    bool isInActiveWindow = false;
    String activePrayerName = '';
    Duration elapsedSinceAzan = Duration.zero;

    for (final name in mainPrayers) {
      final pTime = todayTimes[name]!;
      final diff = now.difference(pTime);
      final iqamaMinutes =
          settings.iqamaEnabled ? (settings.prayerIqamaMinutes[name] ?? 20) : 15;
      final windowDuration = Duration(minutes: math.max(15, iqamaMinutes + 2));
      if (!diff.isNegative && diff < windowDuration) {
        isInActiveWindow = true;
        activePrayerName = name;
        elapsedSinceAzan = diff;
        break;
      }
    }

    String nextPrayerName = '';
    Duration remainingToNext = Duration.zero;

    if (!isInActiveWindow) {
      if (now.isBefore(todayTimes['الفجر']!)) {
        nextPrayerName = 'الفجر';
        remainingToNext = todayTimes['الفجر']!.difference(now);
      } else if (now.isBefore(todayTimes['الشروق']!)) {
        nextPrayerName = 'الشروق';
        remainingToNext = todayTimes['الشروق']!.difference(now);
      } else if (now.isBefore(todayTimes['الظهر']!)) {
        nextPrayerName = 'الظهر';
        remainingToNext = todayTimes['الظهر']!.difference(now);
      } else if (now.isBefore(todayTimes['العصر']!)) {
        nextPrayerName = 'العصر';
        remainingToNext = todayTimes['العصر']!.difference(now);
      } else if (now.isBefore(todayTimes['المغرب']!)) {
        nextPrayerName = 'المغرب';
        remainingToNext = todayTimes['المغرب']!.difference(now);
      } else if (now.isBefore(todayTimes['العشاء']!)) {
        nextPrayerName = 'العشاء';
        remainingToNext = todayTimes['العشاء']!.difference(now);
      } else {
        nextPrayerName = 'الفجر (غداً)';
        remainingToNext = tomorrowFajr.difference(now);
      }
    }

    final dateInfo = HijriCalendarHelper.getFormattedDates(
      now,
      dayAdjustment: settings.hijriAdjustment,
    );
    final dailyCard = getTodayDailyCard(now);

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      children: [
        // البطاقة الرئيسية للصلاة القادمة / النشطة
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isInActiveWindow
                  ? [
                      const Color(0xFF1B4D3E).withValues(alpha: 0.85),
                      Colors.black.withValues(alpha: 0.85),
                    ]
                  : [
                      const Color(0xFF1E3E62).withValues(alpha: 0.65),
                      Colors.black.withValues(alpha: 0.75),
                    ],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isInActiveWindow
                  ? Colors.greenAccent.withValues(alpha: 0.4)
                  : Colors.white12,
              width: isInActiveWindow ? 1.5 : 1,
            ),
          ),
          child: Column(
            children: [
              Text(
                isInActiveWindow ? 'حان الآن موعد الأذان' : 'الصلاة القادمة',
                style: TextStyle(
                  fontSize: 15,
                  color: isInActiveWindow ? Colors.greenAccent : Colors.white70,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isInActiveWindow ? activePrayerName : nextPrayerName,
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: Colors.amber,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isInActiveWindow
                    ? 'مضى على الأذان ${formatCountdownDuration(elapsedSinceAzan)}'
                    : 'متبقي ${formatCountdownDuration(remainingToNext)}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              if (isInActiveWindow &&
                  settings.iqamaEnabled &&
                  activePrayerName != 'الشروق') ...[
                const SizedBox(height: 6),
                Builder(
                  builder: (context) {
                    final iqamaMins =
                        settings.prayerIqamaMinutes[activePrayerName] ?? 20;
                    final remainingIqamaSec =
                        (iqamaMins * 60) - elapsedSinceAzan.inSeconds;
                    if (remainingIqamaSec > 0) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black45,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.amberAccent.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.timer,
                              color: Colors.amberAccent,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'متبقي على الإقامة: ${formatCountdownDuration(Duration(seconds: remainingIqamaSec))}',
                              style: const TextStyle(
                                color: Colors.amberAccent,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1B5E20).withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.greenAccent),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.mosque,
                            color: Colors.greenAccent,
                            size: 16,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'حان الآن موعد إقامة الصلاة 🕌',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
              if (isInActiveWindow && settings.autoSilentEnabled) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.4),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.volume_off, color: Colors.redAccent, size: 14),
                      SizedBox(width: 4),
                      Text(
                        'الوضع الصامت التلقائي مفعّل',
                        style: TextStyle(color: Colors.white, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white10),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.calendar_month,
                          color: Colors.amberAccent,
                          size: 15,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${dateInfo['dayName']}، ${dateInfo['hijri']}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'الموافق: ${dateInfo['gregorian']}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          usingOfficialApiTimes
                              ? Icons.verified
                              : Icons.location_on,
                          color: usingOfficialApiTimes
                              ? Colors.greenAccent
                              : Colors.amberAccent,
                          size: 13,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '${settings.locationLabel} • ${PrayerTimesCalculator.shortMethodLabel(PrayerTimesCalculator.resolveEffectiveMethod(settings.selectedMethod, settings.savedLat, settings.savedLng))}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white70,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        if (settings.showDailyPrayerLog) ...[
          const SizedBox(height: 12),
          DailyPrayerLogBar(
            summary: prayerLogSummary,
            onTogglePrayer: onTogglePrayerLog,
          ),
        ],

        const SizedBox(height: 12),

        // بطاقة اليوم القابلة للمشاركة بضغطة واحدة
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFF0A1D2E).withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.amberAccent.withValues(alpha: 0.25),
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                showShareCardSheet(
                  context,
                  title: dailyCard.title,
                  bodyText: dailyCard.text,
                  reference: dailyCard.reference,
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.auto_awesome,
                      color: Colors.amberAccent,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            dailyCard.title,
                            style: const TextStyle(
                              color: Colors.amberAccent,
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            dailyCard.text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.share_rounded,
                        color: Colors.greenAccent,
                        size: 17,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        const SizedBox(height: 14),

        // بطاقات الصلوات الست
        ...todayTimes.keys.map((name) {
          final dt = todayTimes[name]!;
          final isHighlighted =
              (isInActiveWindow && name == activePrayerName) ||
              (!isInActiveWindow && name == nextPrayerName);

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: isHighlighted
                  ? const Color(0xFF16325B).withValues(alpha: 0.82)
                  : const Color(0xFF0F1E36).withValues(alpha: 0.58),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isHighlighted
                    ? Colors.amber.withValues(alpha: 0.45)
                    : Colors.white.withValues(alpha: 0.06),
                width: isHighlighted ? 1.2 : 1,
              ),
            ),
            child: Row(
              children: [
                buildPrayerAtmosphereBadge(
                  name,
                  isHighlighted: isHighlighted,
                  size: 40,
                ),
                const SizedBox(width: 14),
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: isHighlighted ? Colors.amber : Colors.white,
                  ),
                ),
                const Spacer(),
                Text(
                  formatArabicTime12(dt),
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: isHighlighted ? Colors.amberAccent : Colors.white70,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}
