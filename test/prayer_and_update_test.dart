import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:salati_app/data/adhkar_data.dart';
import 'package:salati_app/main.dart';
import 'package:salati_app/services/notification_service.dart';
import 'package:salati_app/widgets/share_card_sheet.dart';

void main() {
  group('PrayerTimesCalculator accuracy & Arabic formatting', () {
    test(
      'matches Jordan Ministry of Awqaf (Method 23) for Amman on 2026-12-08',
      () {
        final times = PrayerTimesCalculator.calculate(
          date: DateTime(2026, 12, 8),
          latitude: 31.9539,
          longitude: 35.9106,
          timezone: 3.0,
          method: 'تلقائي (مستحسن - حسب الدولة والموقع)',
          asrMethod: 'شافعي، مالكي، حنبلي (المعتمد في كافة الدول العربية)',
          adjustments: const {},
        );

        String hm(DateTime dt) =>
            '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

        expect(hm(times['الفجر']!), '05:57');
        expect(hm(times['الشروق']!), '07:24');
        expect(hm(times['الظهر']!), '12:28');
        expect(hm(times['العصر']!), '15:14');
        expect(hm(times['المغرب']!), '17:37');
        expect(hm(times['العشاء']!), '18:59');
      },
    );

    test('calculates Duha, Last Third of Night, and Friday Response Hour accurately', () {
      final tuesday = DateTime(2026, 12, 8); // الثلاثاء
      final todayTimes = PrayerTimesCalculator.calculate(
        date: tuesday,
        latitude: 31.9539,
        longitude: 35.9106,
        timezone: 3.0,
        method: 'تلقائي (مستحسن - حسب الدولة والموقع)',
        asrMethod: 'شافعي، مالكي، حنبلي (المعتمد في كافة الدول العربية)',
        adjustments: const {},
      );
      final tomorrowTimes = PrayerTimesCalculator.calculate(
        date: tuesday.add(const Duration(days: 1)),
        latitude: 31.9539,
        longitude: 35.9106,
        timezone: 3.0,
        method: 'تلقائي (مستحسن - حسب الدولة والموقع)',
        asrMethod: 'شافعي، مالكي، حنبلي (المعتمد في كافة الدول العربية)',
        adjustments: const {},
      );

      final sunnah = PrayerTimesCalculator.calculateSunnahTimes(
        date: tuesday,
        todayTimes: todayTimes,
        tomorrowFajr: tomorrowTimes['الفجر']!,
      );

      // الشروق 07:24 + 15 دقيقة = 07:39، الظهر 12:28 - 10 دقائق = 12:18
      expect(sunnah.duhaStart, DateTime(2026, 12, 8, 7, 39));
      expect(sunnah.duhaEnd, DateTime(2026, 12, 8, 12, 18));
      expect(sunnah.duhaRangeFormatted, '07:39 ص – 12:18 م');

      // المغرب 17:37 إلى فجر الغد (05:58) = 741 دقيقة -> ثلثاها = 494 دقيقة -> 01:51 ص
      final expectedNightSec =
          tomorrowTimes['الفجر']!.difference(todayTimes['المغرب']!).inSeconds;
      final expectedLastThird = todayTimes['المغرب']!.add(
        Duration(seconds: (expectedNightSec * 2 / 3).round()),
      );
      expect(sunnah.lastThirdNightStart, expectedLastThird);
      expect(sunnah.lastThirdNightStart.isAfter(todayTimes['العشاء']!), isTrue);
      expect(sunnah.lastThirdNightStart.isBefore(tomorrowTimes['الفجر']!), isTrue);

      // ساعة الاستجابة: آخر ساعة قبل المغرب
      expect(sunnah.fridayHourStart, DateTime(2026, 12, 8, 16, 37));
      expect(sunnah.fridayHourEnd, DateTime(2026, 12, 8, 17, 37));
      expect(sunnah.isFriday, isFalse);

      // التحقق من تمييز يوم الجمعة
      final friday = DateTime(2026, 12, 11);
      final fridaySunnah = PrayerTimesCalculator.calculateSunnahTimes(
        date: friday,
        todayTimes: todayTimes,
        tomorrowFajr: tomorrowTimes['الفجر']!,
      );
      expect(fridaySunnah.isFriday, isTrue);
    });

    test('formats 12-hour times in pure Arabic without AM/PM', () {
      expect(formatArabicTime12(DateTime(2026, 12, 8, 5, 57)), '05:57 ص');
      expect(formatArabicTime12(DateTime(2026, 12, 8, 12, 28)), '12:28 م');
      expect(formatArabicTime12(DateTime(2026, 12, 8, 15, 14)), '03:14 م');
      expect(formatArabicTime12(DateTime(2026, 12, 8, 0, 5)), '12:05 ص');
    });

    test('migrates old Jordan-Karachi method string to Jordan Awqaf', () {
      final migrated = AppSettingsData.normalizeMethodName(
        'جامعة العلوم الإسلامية بكراتشي (المعتمدة في الأردن - فجر 18° وعشاء 18°)',
      );
      expect(migrated, contains('وزارة الأوقاف الأردنية'));
    });
  });

  group('HijriCalendarHelper adjustment (-2..+2)', () {
    test('shifts Hijri date cleanly by dayAdjustment', () {
      final base = HijriCalendarHelper.getHijriDate(
        DateTime(2026, 12, 8),
        dayAdjustment: 0,
      );
      final plus1 = HijriCalendarHelper.getHijriDate(
        DateTime(2026, 12, 8),
        dayAdjustment: 1,
      );
      final minus2 = HijriCalendarHelper.getHijriDate(
        DateTime(2026, 12, 8),
        dayAdjustment: -2,
      );
      final nextDayBase = HijriCalendarHelper.getHijriDate(
        DateTime(2026, 12, 9),
        dayAdjustment: 0,
      );

      expect(plus1.hijriFormatted, nextDayBase.hijriFormatted);
      expect(minus2.hijriFormatted, isNot(base.hijriFormatted));
      expect(base.day, inInclusiveRange(1, 30));
      expect(base.month, inInclusiveRange(1, 12));
    });
  });

  group('QiblaCalculator math & angular filter', () {
    test('calculates accurate Great-Circle bearing and distance for Amman', () {
      final bearing = QiblaCalculator.calculateBearing(31.9539, 35.9106);
      final distance = QiblaCalculator.calculateDistanceKm(31.9539, 35.9106);

      // اتجاه القبلة من عمّان نحو مكة ~160.8° والمسافة ~1230 كم
      expect(bearing, closeTo(160.8, 0.5));
      expect(distance, closeTo(1231, 15));
    });

    test('handles 0/360 degree wrap-around smoothly without jumps', () {
      expect(QiblaCalculator.shortestAngleDelta(358.0, 2.0), closeTo(4.0, 1e-6));
      expect(QiblaCalculator.shortestAngleDelta(2.0, 358.0), closeTo(-4.0, 1e-6));

      final smoothedCw = QiblaCalculator.smoothAngle(359.0, 1.0, 0.5);
      expect(smoothedCw, closeTo(0.0, 1e-6));

      final smoothedCcw = QiblaCalculator.smoothAngle(1.0, 359.0, 0.5);
      expect(smoothedCcw, closeTo(0.0, 1e-6));
    });
  });

  group('PrayerLogService local persistence', () {
    test('toggles prayers locally and tracks weekly completed count', () async {
      SharedPreferences.setMockInitialValues({});
      final day = DateTime(2026, 12, 9);

      final initial = await PrayerLogService.loadSummary(day);
      expect(initial.weeklyCompleted, 0);
      expect(initial.weeklyTotal, 35);

      final afterFajr = await PrayerLogService.togglePrayer(day, 'الفجر');
      expect(afterFajr.todayStatus['الفجر'], isTrue);
      expect(afterFajr.weeklyCompleted, 1);

      final afterDhuhr = await PrayerLogService.togglePrayer(day, 'الظهر');
      expect(afterDhuhr.weeklyCompleted, 2);

      final toggledOff = await PrayerLogService.togglePrayer(day, 'الفجر');
      expect(toggledOff.todayStatus['الفجر'], isFalse);
      expect(toggledOff.weeklyCompleted, 1);
    });
  });

  group('AppSettingsData serialization & clamping', () {
    test(
      'persists all toggles including Friday response hour, clamps ranges, and cleans GPS label',
      () async {
        SharedPreferences.setMockInitialValues({});
        final original = AppSettingsData(
          locationLabel: AppSettingsData.cleanLocationLabel('عمّان، الأردن (GPS)'),
          hijriAdjustment: 2,
          ongoingCountdownEnabled: false,
          morningAdhkarReminderEnabled: false,
          eveningAdhkarReminderEnabled: true,
          sunnahFastingReminderEnabled: true,
          whiteDaysReminderEnabled: true,
          showDailyPrayerLog: false,
          periodicDhikrEnabled: false,
          periodicDhikrIntervalHours: 3,
          periodicDhikrNightQuietEnabled: false,
          fridayResponseHourReminderEnabled: false,
        );
        await original.saveToPrefs();

        final loaded = await AppSettingsData.loadFromPrefs();
        expect(loaded.locationLabel, 'عمّان، الأردن (تلقائي)');
        expect(loaded.hijriAdjustment, 2);
        expect(loaded.ongoingCountdownEnabled, isFalse);
        expect(loaded.morningAdhkarReminderEnabled, isFalse);
        expect(loaded.eveningAdhkarReminderEnabled, isTrue);
        expect(loaded.sunnahFastingReminderEnabled, isTrue);
        expect(loaded.whiteDaysReminderEnabled, isTrue);
        expect(loaded.showDailyPrayerLog, isFalse);
        expect(loaded.periodicDhikrEnabled, isFalse);
        expect(loaded.periodicDhikrIntervalHours, 3);
        expect(loaded.periodicDhikrNightQuietEnabled, isFalse);
        expect(loaded.fridayResponseHourReminderEnabled, isFalse);

        final clampedHigh = AppSettingsData.fromJson({
          'hijriAdjustment': 9,
          'periodicDhikrIntervalHours': 12,
        });
        final clampedLow = AppSettingsData.fromJson({
          'hijriAdjustment': -7,
          'periodicDhikrIntervalHours': 0,
        });
        expect(clampedHigh.hijriAdjustment, 2);
        expect(clampedLow.hijriAdjustment, -2);
        expect(clampedHigh.periodicDhikrIntervalHours, 4);
        expect(clampedLow.periodicDhikrIntervalHours, 1);
      },
    );
  });

  group('Authentic Adhkar & 60 Daily Cards integrity', () {
    test('contains 60 verified daily cards with reflections and zero unsupported glyphs', () {
      expect(kMorningAdhkar.length, greaterThanOrEqualTo(15));
      expect(kEveningAdhkar.length, greaterThanOrEqualTo(15));
      expect(kTasbihPresets.length, greaterThanOrEqualTo(6));
      expect(kDailyCards.length, 60);

      for (final item in [...kMorningAdhkar, ...kEveningAdhkar]) {
        expect(item.id.trim(), isNotEmpty);
        expect(item.title.trim(), isNotEmpty);
        expect(item.text.trim(), isNotEmpty);
        expect(item.text.contains('\u06DD'), isFalse);
        expect(item.text.contains('\uFD3E'), isFalse);
        expect(item.text.contains('\uFD3F'), isFalse);
        expect(item.repeat, greaterThan(0));
        expect(item.source.trim(), isNotEmpty);
      }

      for (final card in kDailyCards) {
        expect(card.title.trim(), isNotEmpty);
        expect(card.text.trim(), isNotEmpty);
        expect(card.reference.trim(), isNotEmpty);
        expect(card.reflection?.trim() ?? '', isNotEmpty);
        expect(card.text.contains('\u06DD'), isFalse);
        expect(card.text.contains('\uFD3E'), isFalse);
        expect(card.text.contains('\uFD3F'), isFalse);
        expect(card.reflection!.contains('\u06DD'), isFalse);
        expect(card.reflection!.contains('\uFD3E'), isFalse);
        expect(card.reflection!.contains('\uFD3F'), isFalse);
      }

      final todayCard = getTodayDailyCard(DateTime(2026, 12, 10));
      expect(todayCard.text.trim(), isNotEmpty);
      expect(kPeriodicDhikrMessages.length, greaterThanOrEqualTo(12));
      for (final msg in kPeriodicDhikrMessages) {
        expect(msg.trim(), isNotEmpty);
      }
    });
  });

  group('Clean pure sharing text without URLs or promotional clutter', () {
    test('buildCleanShareText includes body, reflection, reference and ZERO URLs', () {
      final card = kDailyCards.first;
      final shared = buildCleanShareText(
        bodyText: card.text,
        reflection: card.reflection,
        reference: card.reference,
      );

      expect(shared, contains(card.text));
      expect(shared, contains(card.reflection!));
      expect(shared, contains(card.reference));
      expect(shared.toLowerCase(), isNot(contains('http')));
      expect(shared.toLowerCase(), isNot(contains('github')));
      expect(shared.toLowerCase(), isNot(contains('fayez')));
      expect(shared, isNot(contains('بدون إعلانات')));
      expect(shared, isNot(contains('من تطبيق صلاتي')));
    });
  });

  group('Periodic Dhikr scheduler with night quiet window', () {
    test('respects interval hours and skips 23:00-06:59 when night quiet is enabled', () {
      final start = DateTime(2026, 12, 9, 21, 10);
      final quietItems = NotificationService.buildPeriodicDhikrReminders(
        now: start,
        intervalHours: 2,
        nightQuietEnabled: true,
        messages: kPeriodicDhikrMessages,
        horizonHours: 24,
      );

      expect(quietItems, isNotEmpty);
      for (final item in quietItems) {
        expect(item.channelId, NotificationService.periodicDhikrChannelId);
        expect(item.time.hour >= 7 && item.time.hour < 23, isTrue);
      }

      final allNightItems = NotificationService.buildPeriodicDhikrReminders(
        now: start,
        intervalHours: 2,
        nightQuietEnabled: false,
        messages: kPeriodicDhikrMessages,
        horizonHours: 24,
      );
      expect(allNightItems.length, greaterThan(quietItems.length));
    });
  });

  group('Unified NotificationService voice mapping', () {
    test('maps takbeer mode and voices correctly', () {
      expect(
        NotificationService.resolveNativeVoiceKey(
          prayerName: 'الظهر',
          voiceName: 'أذان الحرم المكي (الشيخ علي ملا)',
          athanMode: 'تكبير فقط (الله أكبر مرتين)',
        ),
        'athan_takbeer',
      );
      expect(
        NotificationService.resolveNativeVoiceKey(
          prayerName: 'الفجر',
          voiceName: 'أذان الفجر (الصلاة خير من النوم)',
          athanMode: 'أذان كامل',
        ),
        'athan_fajr',
      );
      expect(
        NotificationService.resolveNativeVoiceKey(
          prayerName: 'المغرب',
          voiceName: 'أذان المسجد الأقصى المبارك',
          athanMode: 'أذان كامل',
        ),
        'athan_quds',
      );
    });
  });

  group('GitHub update version comparison', () {
    test('detects newer version for 1.4.0 over 1.3.0 and 1.2.0', () {
      expect(currentAppVersion, '1.4.0');
      expect(isNewerVersion('1.4.0', '1.3.0'), isTrue);
      expect(isNewerVersion('v1.4.0', '1.2.0'), isTrue);
      expect(isNewerVersion('1.4.0', '1.4.0'), isFalse);
      expect(isNewerVersion('1.3.0', '1.4.0'), isFalse);
    });
  });

  group('SettingsScreen auto-save & close resilience', () {
    testWidgets(
      'auto-saves changes immediately and returns updated settings on back',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final initial = AppSettingsData(
          autoLocation: false,
          vibration: true,
          reminderMinutes: 10,
          sunnahFastingReminderEnabled: false,
        );
        AppSettingsData? liveUpdated;
        AppSettingsData? poppedResult;

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    poppedResult = await Navigator.push<AppSettingsData>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SettingsScreen(
                          initialSettings: initial,
                          onSettingsChanged: (s) => liveUpdated = s,
                        ),
                      ),
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        final vibrationTile =
            find.widgetWithText(SwitchListTile, 'الاهتزاز مع الأذان');
        await tester.scrollUntilVisible(vibrationTile, 250);
        await tester.ensureVisible(vibrationTile);
        await tester.pumpAndSettle();
        await tester.tap(vibrationTile);
        await tester.pumpAndSettle();

        final fastingTile =
            find.widgetWithText(SwitchListTile, 'تذكير صيام الاثنين والخميس');
        await tester.scrollUntilVisible(fastingTile, 300);
        await tester.ensureVisible(fastingTile);
        await tester.pumpAndSettle();
        await tester.tap(fastingTile);
        await tester.pumpAndSettle();

        final savedBeforeBack = await AppSettingsData.loadFromPrefs();
        expect(savedBeforeBack.vibration, isFalse);
        expect(savedBeforeBack.sunnahFastingReminderEnabled, isTrue);
        expect(liveUpdated?.vibration, isFalse);
        expect(liveUpdated?.sunnahFastingReminderEnabled, isTrue);

        await tester.tap(find.byIcon(Icons.arrow_forward_ios));
        await tester.pumpAndSettle();

        expect(poppedResult, isNotNull);
        expect(poppedResult!.vibration, isFalse);
        expect(poppedResult!.sunnahFastingReminderEnabled, isTrue);
      },
    );
  });
}
