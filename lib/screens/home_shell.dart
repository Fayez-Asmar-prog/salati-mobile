import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../data/adhkar_data.dart';
import '../models/app_settings.dart';
import '../services/hijri_helper.dart';
import '../services/notification_service.dart';
import '../services/prayer_calculator.dart';
import '../services/prayer_log_service.dart';
import 'adhkar_tasbih_screen.dart';
import 'prayer_times_tab.dart';
import 'qibla_screen.dart';
import 'settings_screen.dart';

/// الهيكل الرئيسي للتطبيق بشريط تنقل سفلي زجاجي أنيق (المواقيت، الأذكار والمسبحة، القبلة)
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late AppSettingsData settings;
  Timer? _ticker;
  DateTime _now = DateTime.now();
  int _lastScheduledDay = -1;
  bool _usingOfficialApiTimes = false;
  int _currentTabIndex = 0;
  bool _isSettingsOpen = false;

  PrayerLogSummary _prayerLogSummary = const PrayerLogSummary(
    todayStatus: {
      'الفجر': false,
      'الظهر': false,
      'العصر': false,
      'المغرب': false,
      'العشاء': false,
    },
    weeklyCompleted: 0,
  );

  static const List<String> _tabTitles = [
    'صلاتي',
    'الأذكار والمسبحة',
    'اتجاه القبلة',
  ];

  @override
  void initState() {
    super.initState();
    settings = AppSettingsData();
    _loadInitialState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final current = DateTime.now();
      if (mounted) {
        setState(() {
          _now = current;
        });
      }
      if (_lastScheduledDay != -1 && _lastScheduledDay != current.day) {
        _lastScheduledDay = current.day;
        _reloadPrayerLog();
        _syncTimingsAndSchedule();
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _loadInitialState() async {
    final loaded = await AppSettingsData.loadFromPrefs();
    final logSummary = await PrayerLogService.loadSummary(DateTime.now());
    if (mounted) {
      setState(() {
        settings = loaded;
        _prayerLogSummary = logSummary;
      });
    } else {
      settings = loaded;
      _prayerLogSummary = logSummary;
    }

    _lastScheduledDay = DateTime.now().day;
    await _scheduleAllNotificationsAndWidget();
    await _syncTimingsAndSchedule();
    if (settings.autoLocation) {
      await _refreshGpsLocationSilently();
    }
  }

  Future<void> _reloadPrayerLog() async {
    final logSummary = await PrayerLogService.loadSummary(DateTime.now());
    if (mounted) {
      setState(() => _prayerLogSummary = logSummary);
    }
  }

  Future<void> _togglePrayerLog(String prayerName) async {
    final updated = await PrayerLogService.togglePrayer(
      DateTime.now(),
      prayerName,
    );
    if (mounted) {
      setState(() => _prayerLogSummary = updated);
    }
  }

  Future<void> _refreshGpsLocationSilently() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }

      Position? pos = await Geolocator.getLastKnownPosition();
      try {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 10),
          ),
        );
      } catch (_) {}

      if (pos == null) return;

      final moved =
          (pos.latitude - settings.savedLat).abs() > 0.01 ||
          (pos.longitude - settings.savedLng).abs() > 0.01;

      if (moved || settings.locationLabel.isEmpty) {
        final nearestName = SettingsScreenStateHelper.resolveLabel(
          pos.latitude,
          pos.longitude,
        );
        if (mounted) {
          setState(() {
            settings.savedLat = pos!.latitude;
            settings.savedLng = pos.longitude;
            settings.locationLabel = nearestName;
          });
        } else {
          settings.savedLat = pos.latitude;
          settings.savedLng = pos.longitude;
          settings.locationLabel = nearestName;
        }
        await settings.saveToPrefs();
        await _syncTimingsAndSchedule();
      }
    } catch (e) {
      debugPrint('Location check skipped: $e');
    }
  }

  Future<void> _syncTimingsAndSchedule({bool forceNetwork = false}) async {
    final now = DateTime.now();
    final updatedCurrent = await AladhanCalendarService.instance
        .syncMonthTimings(
          date: now,
          lat: settings.savedLat,
          lng: settings.savedLng,
          method: settings.selectedMethod,
          forceNetwork: forceNetwork,
        );
    if (now.day >= 24) {
      final nextMonth = DateTime(now.year, now.month + 1, 1);
      await AladhanCalendarService.instance.syncMonthTimings(
        date: nextMonth,
        lat: settings.savedLat,
        lng: settings.savedLng,
        method: settings.selectedMethod,
        forceNetwork: forceNetwork,
      );
    }

    final hasApi =
        AladhanCalendarService.instance.getCachedDayTimings(
          date: now,
          lat: settings.savedLat,
          lng: settings.savedLng,
          method: settings.selectedMethod,
          adjustments: settings.prayerAdjustments,
        ) !=
        null;

    if (mounted) {
      setState(() => _usingOfficialApiTimes = hasApi);
    }
    if (updatedCurrent || forceNetwork || hasApi) {
      await _scheduleAllNotificationsAndWidget();
    }
  }

  Map<String, DateTime> _getPrayerTimesFor(DateTime targetDate) {
    final cached = AladhanCalendarService.instance.getCachedDayTimings(
      date: targetDate,
      lat: settings.savedLat,
      lng: settings.savedLng,
      method: settings.selectedMethod,
      adjustments: settings.prayerAdjustments,
    );
    if (cached != null) return cached;

    final tzHours = targetDate.timeZoneOffset.inMinutes / 60.0;
    return PrayerTimesCalculator.calculate(
      date: targetDate,
      latitude: settings.savedLat,
      longitude: settings.savedLng,
      timezone: tzHours,
      method: settings.selectedMethod,
      asrMethod: settings.asrMethod,
      adjustments: settings.prayerAdjustments,
    );
  }

  Future<void> _scheduleAllNotificationsAndWidget() async {
    const mainPrayers = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];
    final List<ScheduledPrayer> prayerList = [];
    final List<SpiritualReminderItem> spiritualReminders = [];
    int idCounter = 1;
    final now = DateTime.now();

    // 1. جدولة الصلوات الخمس + أذكار الصباح والمساء للأيام السبعة القادمة
    for (int day = 0; day < 7; day++) {
      final targetDate = now.add(Duration(days: day));
      final times = _getPrayerTimesFor(targetDate);

      for (final name in mainPrayers) {
        final pTime = times[name];
        if (pTime != null && pTime.isAfter(now)) {
          final pVolume = settings.prayerVolumes[name] ?? 100;
          final pVoice =
              settings.prayerVoices[name] ?? settings.selectedAthanVoice;
          final pMode = settings.prayerModes[name] ?? settings.athanMode;
          final pSilent =
              settings.autoSilentEnabled ? settings.autoSilentDuration : 0;
          final pIqama =
              settings.iqamaEnabled
                  ? (settings.prayerIqamaMinutes[name] ?? 20)
                  : 0;

          prayerList.add(
            ScheduledPrayer(
              id: idCounter++,
              prayerName: name,
              time: pTime,
              athanMode: pMode,
              athanSound: settings.athanSound,
              voiceName: pVoice,
              vibration: settings.vibration,
              reminderMinutes: settings.reminderMinutes,
              volume: pVolume,
              autoSilentMinutes: pSilent,
              iqamaMinutes: pIqama,
              stopWithVolumeButtons: settings.stopWithVolumeButtons,
              stopWithShake: settings.stopWithShake,
            ),
          );
        }
      }

      // تذكير أذكار الصباح بعد الفجر بـ 20 دقيقة
      if (settings.morningAdhkarReminderEnabled && times['الفجر'] != null) {
        final morningTime = times['الفجر']!.add(const Duration(minutes: 20));
        if (morningTime.isAfter(now)) {
          spiritualReminders.add(
            SpiritualReminderItem(
              id: 2001 + day,
              title: '☀️ أذكار الصباح',
              body: 'حان وقت أذكار الصباح لحفظ يومك وبركته بإذن الله.',
              time: morningTime,
            ),
          );
        }
      }

      // تذكير أذكار المساء بعد العصر بـ 20 دقيقة
      if (settings.eveningAdhkarReminderEnabled && times['العصر'] != null) {
        final eveningTime = times['العصر']!.add(const Duration(minutes: 20));
        if (eveningTime.isAfter(now)) {
          spiritualReminders.add(
            SpiritualReminderItem(
              id: 2101 + day,
              title: '🌙 أذكار المساء',
              body: 'لا تنسَ أذكار المساء لتكون في حفظ الله وأمانه.',
              time: eveningTime,
            ),
          );
        }
      }
    }

    // 2. تذكير صيام الاثنين والخميس (مساء الأحد والأربعاء الساعة 8:00 م) للأسبوعين القادمين
    if (settings.sunnahFastingReminderEnabled) {
      int fastingId = 2201;
      for (int day = 0; day < 14; day++) {
        final target = now.add(Duration(days: day));
        if (target.weekday == DateTime.sunday ||
            target.weekday == DateTime.wednesday) {
          final reminderDt = DateTime(
            target.year,
            target.month,
            target.day,
            20,
            0,
          );
          if (reminderDt.isAfter(now)) {
            final tomorrowName =
                target.weekday == DateTime.sunday ? 'الاثنين' : 'الخميس';
            spiritualReminders.add(
              SpiritualReminderItem(
                id: fastingId++,
                title: '🌙 تذكير بصيام السنّة غداً ($tomorrowName)',
                body:
                    'تُعرض الأعمال يومي الاثنين والخميس؛ انوِ الصيام إن استطعت وتقبّل الله منك.',
                time: reminderDt,
              ),
            );
          }
        }
      }
    }

    // 3. تذكير صيام الأيام البيض (مساء 12 و13 و14 هجرياً الساعة 8:00 م) لـ 35 يوماً قادماً
    if (settings.whiteDaysReminderEnabled) {
      int whiteDayId = 2301;
      for (int day = 0; day < 35; day++) {
        final target = now.add(Duration(days: day));
        final hijri = HijriCalendarHelper.getHijriDate(
          target,
          dayAdjustment: settings.hijriAdjustment,
        );
        if (hijri.day == 12 || hijri.day == 13 || hijri.day == 14) {
          final reminderDt = DateTime(
            target.year,
            target.month,
            target.day,
            20,
            0,
          );
          if (reminderDt.isAfter(now)) {
            final nextHijriDay = hijri.day + 1;
            spiritualReminders.add(
              SpiritualReminderItem(
                id: whiteDayId++,
                title: '🌕 تذكير بصيام الأيام البيض غداً',
                body:
                    'غداً هو اليوم $nextHijriDay من شهر ${hijri.monthName} — صيام الأيام البيض كصيام الدهر.',
                time: reminderDt,
              ),
            );
          }
        }
      }
    }

    // 4. التذكير الدوري بالذكر والاستغفار (كل 1 / 2 / 3 / 4 ساعات مع احترام عدم الإزعاج ليلاً)
    if (settings.periodicDhikrEnabled) {
      spiritualReminders.addAll(
        NotificationService.buildPeriodicDhikrReminders(
          now: now,
          intervalHours: settings.periodicDhikrIntervalHours,
          nightQuietEnabled: settings.periodicDhikrNightQuietEnabled,
          messages: kPeriodicDhikrMessages,
        ),
      );
    }

    // 5. تذكير ساعة الاستجابة يوم الجمعة (قبل مغرب الجمعة بساعة) للأسبوعين القادمين
    if (settings.fridayResponseHourReminderEnabled) {
      int fridayId = 2401;
      for (int day = 0; day < 14; day++) {
        final target = now.add(Duration(days: day));
        if (target.weekday == DateTime.friday) {
          final dayTimes = _getPrayerTimesFor(target);
          final maghrib = dayTimes['المغرب'];
          if (maghrib != null) {
            final reminderDt = maghrib.subtract(const Duration(hours: 1));
            if (reminderDt.isAfter(now)) {
              spiritualReminders.add(
                SpiritualReminderItem(
                  id: fridayId++,
                  title: '🤲 ساعة الاستجابة يوم الجمعة',
                  body:
                      'بقيت ساعة على مغرب يوم الجمعة — أكثر من الدعاء والاستغفار والصلاة على النبي ﷺ.',
                  time: reminderDt,
                ),
              );
            }
          }
        }
      }
    }

    // الانتظار الحتمي لإكمال جدولة التنبيهات و cancelAll() قبل تحديث الويدجت والإشعار الثابت
    await NotificationService().schedulePrayersList(
      prayerList,
      spiritualReminders: spiritualReminders,
    );
    await _syncWidgetAndOngoingNotification();
  }

  Future<void> _syncWidgetAndOngoingNotification() async {
    try {
      final now = DateTime.now();
      const allNames = ['الفجر', 'الشروق', 'الظهر', 'العصر', 'المغرب', 'العشاء'];
      final widgetEntries = <Map<String, dynamic>>[];

      for (int day = 0; day < 7; day++) {
        final targetDate = now.add(Duration(days: day));
        final dayKey =
            '${targetDate.year}-${targetDate.month.toString().padLeft(2, '0')}-${targetDate.day.toString().padLeft(2, '0')}';
        final times = _getPrayerTimesFor(targetDate);
        final hijri = HijriCalendarHelper.getHijriDate(
          targetDate,
          dayAdjustment: settings.hijriAdjustment,
        ).hijriFormatted;

        for (final name in allNames) {
          final dt = times[name];
          if (dt != null) {
            widgetEntries.add({
              'name': name,
              'dayKey': dayKey,
              'timeMillis': dt.millisecondsSinceEpoch,
              'displayTime': formatArabicTime12(dt),
              'hijriDate': hijri,
            });
          }
        }
      }

      final todayHijri = HijriCalendarHelper.getHijriDate(
        now,
        dayAdjustment: settings.hijriAdjustment,
      ).hijriFormatted;

      await NotificationService().updateHomeWidget(
        locationLabel: settings.locationLabel,
        hijriDate: todayHijri,
        prayersJson: jsonEncode(widgetEntries),
        ongoingEnabled: settings.ongoingCountdownEnabled,
      );
    } catch (e) {
      debugPrint('Error syncing widget and ongoing notification: $e');
    }
  }

  Future<void> _openSettings() async {
    // إيقاف حساسات القبلة والتقاط زر الصوت للمسبحة أثناء التواجد في الإعدادات
    if (mounted) {
      setState(() => _isSettingsOpen = true);
    } else {
      _isSettingsOpen = true;
    }
    unawaited(NotificationService().setTasbihVolumeCapture(false));

    final previousAutoLoc = settings.autoLocation;
    final previousLat = settings.savedLat;
    final previousLng = settings.savedLng;
    final previousMethod = settings.selectedMethod;

    AppSettingsData? updated;
    try {
      updated = await Navigator.push<AppSettingsData>(
        context,
        MaterialPageRoute(
          builder: (context) => SettingsScreen(
            initialSettings: settings,
            onSettingsChanged: (liveSettings) {
              if (!mounted) return;
              setState(() {
                settings = liveSettings.clone();
              });
              unawaited(_scheduleAllNotificationsAndWidget());
            },
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSettingsOpen = false);
      } else {
        _isSettingsOpen = false;
      }
    }

    final effectiveSettings = updated ?? await AppSettingsData.loadFromPrefs();
    if (!mounted) return;

    setState(() {
      settings = effectiveSettings.clone();
    });
    await settings.saveToPrefs();
    await _scheduleAllNotificationsAndWidget();

    final needsApiSync =
        (settings.savedLat - previousLat).abs() > 0.001 ||
        (settings.savedLng - previousLng).abs() > 0.001 ||
        settings.selectedMethod != previousMethod ||
        !_usingOfficialApiTimes;

    if (needsApiSync) {
      await _syncTimingsAndSchedule(forceNetwork: true);
    }
    if (settings.autoLocation && (!previousAutoLoc || needsApiSync)) {
      await _refreshGpsLocationSilently();
    }
  }

  @override
  Widget build(BuildContext context) {
    final todayTimes = _getPrayerTimesFor(_now);
    final tomorrowTimes = _getPrayerTimesFor(
      _now.add(const Duration(days: 1)),
    );
    final tomorrowFajr = tomorrowTimes['الفجر']!;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF020914),
        extendBody: false,
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(
            image: DecorationImage(
              image: const AssetImage('assets/bg.jpg'),
              fit: BoxFit.cover,
              colorFilter: ColorFilter.mode(
                Colors.black.withValues(alpha: 0.65),
                BlendMode.darken,
              ),
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                // الشريط العلوي الموحّد مع زر الإعدادات واضح دائماً
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const SizedBox(width: 48),
                      Text(
                        _tabTitles[_currentTabIndex],
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      IconButton(
                        tooltip: 'الإعدادات',
                        icon: const Icon(
                          Icons.settings_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                        onPressed: _openSettings,
                      ),
                    ],
                  ),
                ),

                // محتوى التبويبات الثلاثة (جاهز لتوسعته بتبويب القرآن لاحقاً)
                Expanded(
                  child: IndexedStack(
                    index: _currentTabIndex,
                    children: [
                      PrayerTimesTab(
                        now: _now,
                        settings: settings,
                        todayTimes: todayTimes,
                        tomorrowFajr: tomorrowFajr,
                        usingOfficialApiTimes: _usingOfficialApiTimes,
                        prayerLogSummary: _prayerLogSummary,
                        onTogglePrayerLog: _togglePrayerLog,
                      ),
                      AdhkarTasbihScreen(
                        isVisible: _currentTabIndex == 1 && !_isSettingsOpen,
                      ),
                      QiblaScreen(
                        settings: settings,
                        isVisible: _currentTabIndex == 2 && !_isSettingsOpen,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF061121).withValues(alpha: 0.96),
            border: Border(
              top: BorderSide(
                color: Colors.amberAccent.withValues(alpha: 0.2),
                width: 1,
              ),
            ),
          ),
          child: SafeArea(
            top: false,
            child: NavigationBarTheme(
              data: NavigationBarThemeData(
                backgroundColor: Colors.transparent,
                indicatorColor: const Color(0xFF1B5E20).withValues(alpha: 0.65),
                labelTextStyle: WidgetStateProperty.resolveWith((states) {
                  final selected = states.contains(WidgetState.selected);
                  return TextStyle(
                    color: selected ? Colors.amberAccent : Colors.white60,
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  );
                }),
                iconTheme: WidgetStateProperty.resolveWith((states) {
                  final selected = states.contains(WidgetState.selected);
                  return IconThemeData(
                    color: selected ? Colors.amberAccent : Colors.white60,
                    size: 24,
                  );
                }),
              ),
              child: NavigationBar(
                height: 66,
                selectedIndex: _currentTabIndex,
                onDestinationSelected: (idx) {
                  setState(() => _currentTabIndex = idx);
                },
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.access_time_outlined),
                    selectedIcon: Icon(Icons.access_time_filled_rounded),
                    label: 'المواقيت',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.menu_book_outlined),
                    selectedIcon: Icon(Icons.menu_book_rounded),
                    label: 'الأذكار والمسبحة',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.explore_outlined),
                    selectedIcon: Icon(Icons.explore_rounded),
                    label: 'القبلة',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SettingsScreenStateHelper {
  static String resolveLabel(double lat, double lng) {
    PresetCity? closest;
    double minDist = double.infinity;
    for (final city in kPresetCities) {
      final dLat = lat - city.lat;
      final dLng = lng - city.lng;
      final dist = dLat * dLat + dLng * dLng;
      if (dist < minDist) {
        minDist = dist;
        closest = city;
      }
    }
    if (closest != null && minDist < 0.20) {
      return '${closest.name} (تلقائي)';
    }
    return 'موقعك الحالي (${lat.toStringAsFixed(2)}، ${lng.toStringAsFixed(2)})';
  }
}
