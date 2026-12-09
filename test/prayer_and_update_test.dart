import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:salati_app/main.dart';
import 'package:salati_app/notification_service.dart';

void main() {
  group('PrayerTimesCalculator accuracy', () {
    test('matches Jordan Ministry of Awqaf (Method 23) for Amman on 2026-12-08', () {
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
    });

    test('migrates old Jordan-Karachi method string to Jordan Awqaf', () {
      final migrated = AppSettingsData.normalizeMethodName(
        'جامعة العلوم الإسلامية بكراتشي (المعتمدة في الأردن - فجر 18° وعشاء 18°)',
      );
      expect(migrated, contains('وزارة الأوقاف الأردنية'));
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
    test('detects newer version for 1.2.0 over 1.1.0', () {
      expect(currentAppVersion, '1.2.0');
      expect(isNewerVersion('1.2.0', '1.1.0'), isTrue);
      expect(isNewerVersion('v1.2.0', '1.1.0'), isTrue);
      expect(isNewerVersion('1.2.0', '1.2.0'), isFalse);
      expect(isNewerVersion('1.1.0', '1.2.0'), isFalse);
    });
  });

  group('SettingsScreen auto-save & close resilience', () {
    testWidgets('auto-saves changes immediately and returns updated settings on back', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final initial = AppSettingsData(
        autoLocation: false,
        vibration: true,
        reminderMinutes: 10,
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

      // التعديل على مفتاح الاهتزاز يتحقق من الحفظ الفوري
      final vibrationTile = find.widgetWithText(SwitchListTile, 'الاهتزاز مع الأذان');
      await tester.scrollUntilVisible(vibrationTile, 200);
      await tester.tap(vibrationTile);
      await tester.pumpAndSettle();

      final savedBeforeBack = await AppSettingsData.loadFromPrefs();
      expect(savedBeforeBack.vibration, isFalse);
      expect(liveUpdated?.vibration, isFalse);

      // الضغط على سهم الرجوع بالأعلى يجب ألا يتعطل حتى مع AudioPlayer ويعيد الإعدادات المحدثة
      await tester.tap(find.byIcon(Icons.arrow_forward_ios));
      await tester.pumpAndSettle();

      expect(poppedResult, isNotNull);
      expect(poppedResult!.vibration, isFalse);
    });
  });
}
