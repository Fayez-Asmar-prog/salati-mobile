import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class ScheduledPrayer {
  final int id;
  final String prayerName;
  final DateTime time;
  final String athanMode;
  final bool athanSound;
  final String voiceName;
  final bool vibration;
  final int reminderMinutes;
  final int volume;
  final int autoSilentMinutes;
  final int iqamaMinutes;
  final bool stopWithVolumeButtons;
  final bool stopWithShake;

  ScheduledPrayer({
    required this.id,
    required this.prayerName,
    required this.time,
    required this.athanMode,
    required this.athanSound,
    required this.voiceName,
    required this.vibration,
    required this.reminderMinutes,
    this.volume = 100,
    this.autoSilentMinutes = 0,
    this.iqamaMinutes = 0,
    this.stopWithVolumeButtons = true,
    this.stopWithShake = false,
  });
}

const MethodChannel _nativeAthanChannel =
    MethodChannel('com.example.salati_app/athan_native');

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  static String resolveNativeVoiceKey({
    required String prayerName,
    required String voiceName,
    required String athanMode,
  }) {
    if (athanMode == 'تكبير فقط (الله أكبر مرتين)') {
      return 'athan_takbeer';
    }
    if (voiceName.contains('الصلاة خير من النوم') ||
        voiceName.contains('الفجر')) {
      return 'athan_fajr';
    }
    if (voiceName.contains('النبوي') || voiceName.contains('المدينة')) {
      return 'athan_madinah';
    }
    if (voiceName.contains('الأقصى') || voiceName.contains('القدس')) {
      return 'athan_quds';
    }
    if (voiceName.contains('مصر') || voiceName.contains('عبد الباسط')) {
      return 'athan_masr';
    }
    if (voiceName.contains('المكي') || voiceName.contains('مكة')) {
      return 'athan_makkah';
    }
    return prayerName == 'الفجر' ? 'athan_fajr' : 'athan_makkah';
  }

  Future<void> initialize() async {
    if (_initialized) return;

    try {
      tz_data.initializeTimeZones();

      const AndroidInitializationSettings androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');

      const InitializationSettings initSettings = InitializationSettings(
        android: androidSettings,
      );

      await _notificationsPlugin.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          debugPrint('Notification clicked: ${response.payload}');
        },
      );

      final androidPlugin = _notificationsPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();

      if (androidPlugin != null) {
        try {
          await androidPlugin.requestNotificationsPermission();
        } catch (_) {}
        try {
          await androidPlugin.requestExactAlarmsPermission();
        } catch (_) {}

        // حذف قنوات الأذان القديمة المكررة من flutter_local_notifications لمنع ازدواجية الصوت نهائياً
        final oldChannelIds = [
          'salati_athan_fajr',
          'salati_athan_makkah',
          'salati_athan_madinah',
          'salati_athan_quds',
          'salati_athan_masr',
          'salati_athan_takbeer',
          'salati_athan_silent',
          'salati_reminder_channel',
          'salati_athan_v3_fajr',
          'salati_athan_v3_makkah',
          'salati_athan_v3_madinah',
          'salati_athan_v3_quds',
          'salati_athan_v3_masr',
          'salati_athan_v3_takbeer',
          'salati_athan_v3_silent',
        ];
        for (final oldId in oldChannelIds) {
          try {
            await androidPlugin.deleteNotificationChannel(oldId);
          } catch (_) {}
        }

        // قناة واحدة فقط للتذكير المسبق قبل الصلاة (أما الأذان نفسه فيُدار حصرياً عبر نظام AthanService الأصلي الموحد)
        const reminderChannel = AndroidNotificationChannel(
          'salati_reminder_channel_v3',
          'تذكير اقتراب موعد الصلاة',
          description: 'إشعار تذكيري قبل دخول وقت الصلاة',
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        );
        await androidPlugin.createNotificationChannel(reminderChannel);
      }

      _initialized = true;
      debugPrint('NotificationService initialized successfully (Unified Native Athan).');
    } catch (e) {
      debugPrint('Error initializing NotificationService: $e');
    }
  }

  /// جدولة قائمة كاملة من مواقيت الصلوات للأيام القادمة عبر نظام تنبيه واحد فقط
  Future<void> schedulePrayersList(List<ScheduledPrayer> prayers) async {
    await initialize();
    await _notificationsPlugin.cancelAll();
    try {
      await _nativeAthanChannel.invokeMethod('cancelAllAlarms');
    } catch (_) {}

    final now = DateTime.now();
    for (final prayer in prayers) {
      if (!prayer.athanSound) continue;
      if (prayer.time.isBefore(now)) continue;

      await _scheduleSinglePrayer(prayer);

      if (prayer.reminderMinutes > 0) {
        final reminderTime =
            prayer.time.subtract(Duration(minutes: prayer.reminderMinutes));
        if (reminderTime.isAfter(now)) {
          await _scheduleReminderNotification(
            id: prayer.id + 1000,
            prayerName: prayer.prayerName,
            reminderTime: reminderTime,
            minutesBefore: prayer.reminderMinutes,
          );
        }
      }
    }
  }

  /// جدولة الأذان حصرياً عبر المنبه الأصلي لأندرويد AlarmManager.setAlarmClock + AthanService
  /// (بدون إشعار مكرر من flutter_local_notifications حتى لا يشتغل الصوت مرتين ولا يعلق أبداً)
  Future<void> _scheduleSinglePrayer(ScheduledPrayer prayer) async {
    try {
      final nativeVoiceName = resolveNativeVoiceKey(
        prayerName: prayer.prayerName,
        voiceName: prayer.voiceName,
        athanMode: prayer.athanMode,
      );

      await _nativeAthanChannel.invokeMethod('schedulePrayer', {
        'id': prayer.id,
        'prayerName': prayer.prayerName,
        'timeMillis': prayer.time.millisecondsSinceEpoch,
        'voiceName': nativeVoiceName,
        'athanMode': prayer.athanMode,
        'vibration': prayer.vibration,
        'volume': prayer.volume / 100.0,
        'autoSilentMinutes': prayer.autoSilentMinutes,
        'iqamaMinutes': prayer.iqamaMinutes,
        'stopWithVolumeButtons': prayer.stopWithVolumeButtons,
        'stopWithShake': prayer.stopWithShake,
      });

      debugPrint(
          'Scheduled unified native Athan for ${prayer.prayerName} at ${prayer.time} (voice=$nativeVoiceName, mode=${prayer.athanMode})');
    } catch (e) {
      debugPrint('Error scheduling prayer ${prayer.prayerName}: $e');
    }
  }

  Future<void> _scheduleReminderNotification({
    required int id,
    required String prayerName,
    required DateTime reminderTime,
    required int minutesBefore,
  }) async {
    try {
      final tzTime = tz.TZDateTime.from(reminderTime, tz.local);

      const androidDetails = AndroidNotificationDetails(
        'salati_reminder_channel_v3',
        'تذكير اقتراب موعد الصلاة',
        channelDescription: 'إشعار تذكيري قبل دخول وقت الصلاة',
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
      );

      try {
        await _notificationsPlugin.zonedSchedule(
          id,
          'اقتراب موعد صلاة $prayerName ⏳',
          'متبقي $minutesBefore دقيقة على موعد صلاة $prayerName',
          tzTime,
          const NotificationDetails(android: androidDetails),
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      } catch (_) {
        await _notificationsPlugin.zonedSchedule(
          id,
          'اقتراب موعد صلاة $prayerName ⏳',
          'متبقي $minutesBefore دقيقة على موعد صلاة $prayerName',
          tzTime,
          const NotificationDetails(android: androidDetails),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      }
    } catch (_) {}
  }

  /// تشغيل تجربة فورية للأذان عبر النظام الأصلي الموحد فقط (يقبل الإيقاف بأي زر فوراً)
  Future<bool> showInstantNotification({
    String prayerName = 'تجربة الأذان',
    String voiceName = 'athan_makkah',
    String athanMode = 'أذان كامل',
    bool vibration = true,
    double volume = 1.0,
    bool stopWithVolumeButtons = true,
    bool stopWithShake = false,
  }) async {
    try {
      await initialize();
      await _nativeAthanChannel.invokeMethod('startInstantAthan', {
        'prayerName': prayerName,
        'voiceName': voiceName,
        'athanMode': athanMode,
        'vibration': vibration,
        'volume': volume,
        'stopWithVolumeButtons': stopWithVolumeButtons,
        'stopWithShake': stopWithShake,
      });
      return true;
    } catch (e) {
      debugPrint('Error showInstantNotification: $e');
      return false;
    }
  }

  /// تشغيل تجربة الأذان بعد عدة ثوانٍ مع قفل الشاشة عبر المنبه الأصلي الموحد فقط
  Future<bool> testAthanNotification({
    int delaySeconds = 5,
    String voiceName = 'athan_makkah',
    String athanMode = 'أذان كامل',
    bool vibration = true,
    double volume = 1.0,
    bool stopWithVolumeButtons = true,
    bool stopWithShake = false,
  }) async {
    try {
      await initialize();
      await _nativeAthanChannel.invokeMethod('testAthan', {
        'delaySeconds': delaySeconds,
        'voiceName': voiceName,
        'athanMode': athanMode,
        'vibration': vibration,
        'volume': volume,
        'stopWithVolumeButtons': stopWithVolumeButtons,
        'stopWithShake': stopWithShake,
      });
      return true;
    } catch (e) {
      debugPrint('Error in testAthanNotification: $e');
      return false;
    }
  }

  Future<void> cancelAllNotifications() async {
    await _notificationsPlugin.cancelAll();
    try {
      await _nativeAthanChannel.invokeMethod('cancelAllAlarms');
      await _nativeAthanChannel.invokeMethod('stopAthan');
    } catch (_) {}
  }

  Future<void> stopAthan() async {
    try {
      await _nativeAthanChannel.invokeMethod('stopAthan');
    } catch (_) {}
  }

  Future<bool> checkDndPermission() async {
    try {
      final res =
          await _nativeAthanChannel.invokeMethod<bool>('checkDndPermission');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> requestDndPermission() async {
    try {
      await _nativeAthanChannel.invokeMethod('requestDndPermission');
    } catch (_) {}
  }

  Future<void> restoreRingerMode() async {
    try {
      await _nativeAthanChannel.invokeMethod('restoreRingerMode');
    } catch (_) {}
  }
}