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

class SpiritualReminderItem {
  final int id;
  final String title;
  final String body;
  final DateTime time;
  final String channelId;
  final String channelName;
  final String channelDescription;

  const SpiritualReminderItem({
    required this.id,
    required this.title,
    required this.body,
    required this.time,
    this.channelId = NotificationService.spiritualChannelId,
    this.channelName = 'تذكيرات الأذكار والصيام',
    this.channelDescription =
        'إشعارات هادئة لأذكار الصباح والمساء وصيام السنّة والأيام البيض',
  });
}

const MethodChannel _nativeAthanChannel =
    MethodChannel('com.example.salati_app/athan_native');

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  static const String spiritualChannelId = 'salati_spiritual_reminders_v1';
  static const String periodicDhikrChannelId = 'salati_periodic_dhikr_v1';

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _channelHandlerBound = false;
  VoidCallback? _onPreviewComplete;
  VoidCallback? _onVolumeTasbihPress;
  Future<void> _scheduleQueue = Future<void>.value();

  void _ensureMethodCallHandler() {
    if (_channelHandlerBound) return;
    _channelHandlerBound = true;
    _nativeAthanChannel.setMethodCallHandler((call) async {
      if (call.method == 'onPreviewComplete') {
        _onPreviewComplete?.call();
      } else if (call.method == 'onVolumeTasbihPress') {
        _onVolumeTasbihPress?.call();
      }
    });
  }

  void setPreviewCompleteCallback(VoidCallback? callback) {
    _onPreviewComplete = callback;
    _ensureMethodCallHandler();
  }

  void setVolumeTasbihCallback(VoidCallback? callback) {
    _onVolumeTasbihPress = callback;
    _ensureMethodCallHandler();
  }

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

  /// توليد قائمة أوقات التذكير الدوري بالذكر والاستغفار خلال الـ 48 ساعة القادمة
  /// مع احترام خيار عدم الإزعاج ليلاً (11 م - 7 ص).
  static List<SpiritualReminderItem> buildPeriodicDhikrReminders({
    required DateTime now,
    required int intervalHours,
    required bool nightQuietEnabled,
    required List<String> messages,
    int horizonHours = 48,
    int startId = 3001,
  }) {
    if (messages.isEmpty) return const [];
    final safeInterval = intervalHours.clamp(1, 4);
    final items = <SpiritualReminderItem>[];

    // البدء من أقرب رأس ساعة قادم يبعد 15 دقيقة على الأقل
    DateTime cursor = DateTime(now.year, now.month, now.day, now.hour)
        .add(const Duration(hours: 1));
    if (cursor.difference(now).inMinutes < 15) {
      cursor = cursor.add(Duration(hours: safeInterval));
    }

    final end = now.add(Duration(hours: horizonHours));
    int index = (now.day + now.hour) % messages.length;
    int id = startId;

    while (!cursor.isAfter(end)) {
      final isNightQuiet =
          nightQuietEnabled && (cursor.hour >= 23 || cursor.hour < 7);
      if (!isNightQuiet && cursor.isAfter(now)) {
        final text = messages[index % messages.length];
        items.add(
          SpiritualReminderItem(
            id: id++,
            title: '📿 ذكر واستغفار',
            body: text,
            time: cursor,
            channelId: periodicDhikrChannelId,
            channelName: 'تذكير الذكر والاستغفار الدوري',
            channelDescription:
                'إشعارات هادئة دورية بالذكر والاستغفار والصلاة على النبي ﷺ',
          ),
        );
        index++;
      }
      cursor = cursor.add(Duration(hours: safeInterval));
    }
    return items;
  }

  Future<void> initialize() async {
    if (_initialized) return;

    try {
      _ensureMethodCallHandler();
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

        // حذف قنوات الأذان القديمة المكررة لمنع ازدواجية الصوت نهائياً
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

        // قناة التذكير قبل الصلاة
        const reminderChannel = AndroidNotificationChannel(
          'salati_reminder_channel_v3',
          'تذكير اقتراب موعد الصلاة',
          description: 'إشعار تذكيري قبل دخول وقت الصلاة',
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        );
        await androidPlugin.createNotificationChannel(reminderChannel);

        // قناة هادئة مستقلة لتذكيرات الأذكار وصيام السنّة والأيام البيض
        const spiritualChannel = AndroidNotificationChannel(
          spiritualChannelId,
          'تذكيرات الأذكار والصيام',
          description:
              'إشعارات هادئة لأذكار الصباح والمساء وصيام السنّة والأيام البيض',
          importance: Importance.defaultImportance,
          playSound: true,
          enableVibration: false,
        );
        await androidPlugin.createNotificationChannel(spiritualChannel);

        // قناة هادئة مستقلة للتذكير الدوري بالذكر والاستغفار
        const periodicDhikrChannel = AndroidNotificationChannel(
          periodicDhikrChannelId,
          'تذكير الذكر والاستغفار الدوري',
          description:
              'إشعارات هادئة دورية بالذكر والاستغفار والصلاة على النبي ﷺ',
          importance: Importance.defaultImportance,
          playSound: true,
          enableVibration: false,
        );
        await androidPlugin.createNotificationChannel(periodicDhikrChannel);
      }

      _initialized = true;
    } catch (e) {
      debugPrint('Error initializing NotificationService: $e');
    }
  }

  /// جدولة قائمة الصلوات + تذكيرات الأذكار والصيام والذكر الدوري بشكل متسلسل آمن
  /// لمنع أي تعارض بين cancelAll() والإشعار الثابت (77702).
  Future<void> schedulePrayersList(
    List<ScheduledPrayer> prayers, {
    List<SpiritualReminderItem> spiritualReminders = const [],
  }) {
    final next = _scheduleQueue.then(
      (_) => _runSchedulePrayersList(
        prayers,
        spiritualReminders: spiritualReminders,
      ),
    );
    _scheduleQueue = next.catchError((_) {});
    return next;
  }

  Future<void> _runSchedulePrayersList(
    List<ScheduledPrayer> prayers, {
    List<SpiritualReminderItem> spiritualReminders = const [],
  }) async {
    await initialize();
    try {
      await _notificationsPlugin.cancelAll();
    } catch (_) {}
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

    for (final item in spiritualReminders) {
      if (item.time.isAfter(now)) {
        await _scheduleSpiritualNotification(item);
      }
    }

    // استعادة الإشعار الثابت فوراً بعد cancelAll() لضمان عدم اختفائه أبداً
    await refreshOngoingCountdown();
  }

  /// جدولة الأذان حصرياً عبر المنبه الأصلي لأندرويد AlarmManager.setAlarmClock + AthanService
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

  Future<void> _scheduleSpiritualNotification(SpiritualReminderItem item) async {
    try {
      final tzTime = tz.TZDateTime.from(item.time, tz.local);

      final androidDetails = AndroidNotificationDetails(
        item.channelId,
        item.channelName,
        channelDescription: item.channelDescription,
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        playSound: true,
        enableVibration: false,
      );

      try {
        await _notificationsPlugin.zonedSchedule(
          item.id,
          item.title,
          item.body,
          tzTime,
          NotificationDetails(android: androidDetails),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      } catch (_) {}
    } catch (_) {}
  }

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
    try {
      await _notificationsPlugin.cancelAll();
    } catch (_) {}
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

  /// تحديث جميع ويدجتات الشاشة الرئيسية والإشعار الثابت للعدّ التنازلي
  Future<void> updateHomeWidget({
    required String locationLabel,
    required String hijriDate,
    required String prayersJson,
    bool? ongoingEnabled,
  }) async {
    try {
      await _nativeAthanChannel.invokeMethod('updateWidgetData', {
        'locationLabel': locationLabel,
        'hijriDate': hijriDate,
        'prayersJson': prayersJson,
        'ongoingEnabled': ?ongoingEnabled,
      });
    } catch (e) {
      debugPrint('Error updating home widget: $e');
    }
  }

  Future<void> setOngoingCountdownEnabled(bool enabled) async {
    try {
      await _nativeAthanChannel.invokeMethod('setOngoingCountdownEnabled', {
        'enabled': enabled,
      });
    } catch (_) {}
  }

  Future<void> refreshOngoingCountdown() async {
    try {
      await _nativeAthanChannel.invokeMethod('refreshOngoingCountdown');
    } catch (_) {}
  }

  Future<void> setTasbihVolumeCapture(bool enabled) async {
    try {
      await _nativeAthanChannel.invokeMethod('setTasbihVolumeCapture', {
        'enabled': enabled,
      });
    } catch (_) {}
  }

  Future<bool> playPreviewAthan({
    required String voiceName,
    double volume = 1.0,
  }) async {
    try {
      final res = await _nativeAthanChannel.invokeMethod<bool>(
        'playPreviewAthan',
        {
          'voiceName': voiceName,
          'volume': volume.clamp(0.05, 1.0),
        },
      );
      return res ?? false;
    } catch (e) {
      debugPrint('Error playPreviewAthan: $e');
      return false;
    }
  }

  Future<void> stopPreviewAthan() async {
    try {
      await _nativeAthanChannel.invokeMethod('stopPreviewAthan');
    } catch (_) {}
  }

  Future<String?> getUpdateCacheDir() async {
    try {
      return await _nativeAthanChannel.invokeMethod<String>('getUpdateCacheDir');
    } catch (_) {
      return null;
    }
  }

  Future<String?> getShareCacheDir() async {
    try {
      return await _nativeAthanChannel.invokeMethod<String>('getShareCacheDir');
    } catch (_) {
      return null;
    }
  }

  Future<void> cleanupUpdateApks() async {
    try {
      await _nativeAthanChannel.invokeMethod('cleanupUpdateApks');
    } catch (_) {}
  }

  Future<bool> canRequestPackageInstalls() async {
    try {
      final res = await _nativeAthanChannel
          .invokeMethod<bool>('canRequestPackageInstalls');
      return res ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> openInstallPermissionSettings() async {
    try {
      await _nativeAthanChannel.invokeMethod('openInstallPermissionSettings');
    } catch (_) {}
  }

  Future<String> installApk(String filePath) async {
    try {
      final res = await _nativeAthanChannel.invokeMethod<String>(
        'installApk',
        {'filePath': filePath},
      );
      return res ?? 'ERROR:EMPTY_RESULT';
    } catch (e) {
      debugPrint('Error installApk: $e');
      return 'ERROR:$e';
    }
  }
}
