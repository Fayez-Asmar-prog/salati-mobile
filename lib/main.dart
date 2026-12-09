import 'package:shared_preferences/shared_preferences.dart';
import 'package:geolocator/geolocator.dart';
import 'notification_service.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

// مفتاح عام للتحكم بالشاشات وإظهار نافذة التحديث
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

// رقم نسختك الحالية
const String currentAppVersion = "1.2.0";

// رابط فحص التحديثات المباشر من GitHub Releases API
const String updateCheckUrl =
    "https://api.github.com/repos/Fayez-Asmar-prog/salati-mobile/releases/latest";

// رابط الموقع الرسمي للتحميل اليدوي
const String officialWebsiteUrl =
    "https://fayez-asmar-prog.github.io/apps/";

// دالة طلب كامل أذونات الهاتف تلقائياً
Future<void> requestAppPermissions() async {
  try {
    await Permission.notification.request();
    await Permission.location.request();
    if (await Permission.scheduleExactAlarm.isDenied) {
      await Permission.scheduleExactAlarm.request();
    }
    if (await Permission.ignoreBatteryOptimizations.isDenied) {
      await Permission.ignoreBatteryOptimizations.request();
    }
  } catch (_) {}
}

// دالة مقارنة الإصدارات بدقة (Semver comparison)
bool isNewerVersion(String remote, String current) {
  try {
    String cleanRemote = remote.trim().replaceAll(RegExp(r'^[vV]'), '');
    String cleanCurrent = current.trim().replaceAll(RegExp(r'^[vV]'), '');

    List<int> remoteParts = cleanRemote
        .split('.')
        .map((e) => int.tryParse(RegExp(r'\d+').firstMatch(e)?.group(0) ?? '0') ?? 0)
        .toList();
    List<int> currentParts = cleanCurrent
        .split('.')
        .map((e) => int.tryParse(RegExp(r'\d+').firstMatch(e)?.group(0) ?? '0') ?? 0)
        .toList();

    int maxLength = remoteParts.length > currentParts.length
        ? remoteParts.length
        : currentParts.length;
    for (int i = 0; i < maxLength; i++) {
      int r = i < remoteParts.length ? remoteParts[i] : 0;
      int c = i < currentParts.length ? currentParts[i] : 0;
      if (r > c) return true;
      if (r < c) return false;
    }
    return false;
  } catch (_) {
    return false;
  }
}

// دالة فحص وجود تحديث جديد وإظهار النافذة المنبثقة
Future<void> checkAppUpdate({bool isManual = false, BuildContext? context}) async {
  try {
    final response = await http.get(
      Uri.parse(updateCheckUrl),
      headers: {
        'Accept': 'application/vnd.github.v3+json',
        'User-Agent': 'Salati-App',
      },
    ).timeout(const Duration(seconds: 10));

    if (context != null && !context.mounted) return;
    final activeContext = context ?? navigatorKey.currentContext;
    if (activeContext == null) return;

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      String rawTag = (data['tag_name'] ?? "").toString();
      String latestVersion = rawTag.trim().replaceAll(RegExp(r'^[vV]'), '');
      if (latestVersion.isEmpty) latestVersion = currentAppVersion;

      String downloadUrl = "";
      if (data['assets'] is List && (data['assets'] as List).isNotEmpty) {
        final assets = data['assets'] as List;
        Map<String, dynamic>? apkAsset;
        for (final item in assets) {
          if (item is Map<String, dynamic>) {
            final name = (item['name'] ?? '').toString().toLowerCase();
            if (name.endsWith('.apk')) {
              apkAsset = item;
              break;
            }
          }
        }
        final chosen = apkAsset ?? (assets[0] is Map<String, dynamic> ? assets[0] as Map<String, dynamic> : null);
        downloadUrl = (chosen?['browser_download_url'] ?? "").toString();
      }
      if (downloadUrl.isEmpty) {
        downloadUrl = data['html_url'] ??
            "https://github.com/Fayez-Asmar-prog/salati-mobile/releases/latest";
      }

      String changeLog = (data['body'] ?? "").toString().trim();
      if (changeLog.isEmpty) {
        changeLog = "تحديثات وتحسينات عامة على أداء وميزات التطبيق.";
      }

      // إذا كانت النسخة على الإنترنت أحدث من نسخة الهاتف
      if (isNewerVersion(latestVersion, currentAppVersion)) {
        showDialog(
          context: activeContext,
          barrierDismissible: false,
          builder: (ctx) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              backgroundColor: const Color(0xFF131F38),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: Colors.white24),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.rocket_launch,
                      color: Colors.greenAccent,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    "تحديث جديد متاح 🚀",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "يتوفر إصدار جديد ($latestVersion) لتطبيق صلاتي.\n(إصدارك الحالي: $currentAppVersion)",
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    "الجديد في هذا التحديث:",
                    style: TextStyle(
                      color: Colors.amberAccent,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 220),
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: SingleChildScrollView(
                      child: Text(
                        changeLog,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.lightBlueAccent,
                        side: BorderSide(
                          color: Colors.lightBlueAccent.withValues(alpha: 0.45),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 12,
                        ),
                      ),
                      icon: const Icon(Icons.language, size: 18),
                      label: const Text(
                        "فتح الموقع الرسمي للتحميل يدوياً",
                        style: TextStyle(fontSize: 13),
                      ),
                      onPressed: () async {
                        final messenger =
                            ScaffoldMessenger.maybeOf(ctx) ??
                            ScaffoldMessenger.maybeOf(activeContext);
                        try {
                          final launched = await launchUrl(
                            Uri.parse(officialWebsiteUrl),
                            mode: LaunchMode.externalApplication,
                          );
                          if (!launched) {
                            messenger?.showSnackBar(
                              const SnackBar(
                                content: Directionality(
                                  textDirection: TextDirection.rtl,
                                  child: Text(
                                    'تعذر فتح المتصفح تلقائياً. افتح: fayez-asmar-prog.github.io/apps',
                                  ),
                                ),
                              ),
                            );
                          }
                        } catch (_) {
                          messenger?.showSnackBar(
                            const SnackBar(
                              content: Directionality(
                                textDirection: TextDirection.rtl,
                                child: Text(
                                  'تعذر فتح المتصفح تلقائياً. افتح: fayez-asmar-prog.github.io/apps',
                                ),
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text(
                    "لاحقاً",
                    style: TextStyle(color: Colors.white60),
                  ),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1B5E20),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.download, size: 18),
                  label: const Text("تحديث الآن"),
                  onPressed: () async {
                    final messenger =
                        ScaffoldMessenger.maybeOf(ctx) ??
                        ScaffoldMessenger.maybeOf(activeContext);
                    try {
                      final uri = Uri.parse(downloadUrl);
                      final launched = await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                      if (!launched) {
                        messenger?.showSnackBar(
                          SnackBar(
                            content: const Directionality(
                              textDirection: TextDirection.rtl,
                              child: Row(
                                children: [
                                  Icon(Icons.error_outline, color: Colors.orangeAccent),
                                  SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'تعذر فتح رابط التحميل تلقائياً. يرجى المحاولة عبر المتصفح.',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            backgroundColor: const Color(0xFF3E1A1A),
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        );
                      }
                    } catch (_) {
                      messenger?.showSnackBar(
                        SnackBar(
                          content: const Directionality(
                            textDirection: TextDirection.rtl,
                            child: Row(
                              children: [
                                Icon(Icons.error_outline, color: Colors.redAccent),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'تعذر فتح رابط التحديث. تأكد من وجود متصفح على الهاتف.',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          backgroundColor: const Color(0xFF3E1A1A),
                          behavior: SnackBarBehavior.floating,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        );
      } else if (isManual) {
        ScaffoldMessenger.of(activeContext).showSnackBar(
          SnackBar(
            content: Directionality(
              textDirection: TextDirection.rtl,
              child: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.greenAccent),
                  const SizedBox(width: 10),
                  Text("أنت تستخدم أحدث إصدار بالفعل (v$currentAppVersion) 🎉"),
                ],
              ),
            ),
            backgroundColor: const Color(0xFF1B3B2B),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } else if (response.statusCode == 403) {
      if (isManual) {
        ScaffoldMessenger.of(activeContext).showSnackBar(
          SnackBar(
            content: const Directionality(
              textDirection: TextDirection.rtl,
              child: Row(
                children: [
                  Icon(Icons.hourglass_top, color: Colors.amberAccent),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'تم تجاوز حد الفحص المؤقت، يرجى المحاولة بعد قليل',
                      style: TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            backgroundColor: const Color(0xFF3E2D12),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } else if (isManual) {
      ScaffoldMessenger.of(activeContext).showSnackBar(
        SnackBar(
          content: Directionality(
            textDirection: TextDirection.rtl,
            child: Row(
              children: [
                const Icon(Icons.info_outline, color: Colors.orangeAccent),
                const SizedBox(width: 10),
                Text("لا توجد تحديثات جديدة حالياً (${response.statusCode})"),
              ],
            ),
          ),
          backgroundColor: const Color(0xFF2C2416),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  } catch (_) {
    final activeContext = (context != null && context.mounted)
        ? context
        : navigatorKey.currentContext;
    if (isManual && activeContext != null && activeContext.mounted) {
      ScaffoldMessenger.of(activeContext).showSnackBar(
        SnackBar(
          content: const Directionality(
            textDirection: TextDirection.rtl,
            child: Row(
              children: [
                Icon(Icons.wifi_off, color: Colors.redAccent),
                SizedBox(width: 10),
                Text("تعذر الاتصال بخادم التحديثات. تأكد من اتصال الإنترنت."),
              ],
            ),
          ),
          backgroundColor: const Color(0xFF3E1A1A),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await AudioPlayer.global.setAudioContext(
      AudioContext(
        android: const AudioContextAndroid(
          isSpeakerphoneOn: true,
          stayAwake: true,
          contentType: AndroidContentType.music,
          usageType: AndroidUsageType.alarm,
          audioFocus: AndroidAudioFocus.gainTransientMayDuck,
        ),
      ),
    );
  } catch (_) {}
  await NotificationService().initialize();
  runApp(const SalatiApp());

  // تشغيل طلب الأذونات وفحص التحديث تلقائياً بعد ثانيتين من فتح التطبيق
  Future.delayed(const Duration(seconds: 2), () {
    requestAppPermissions();
    checkAppUpdate();
  });
}

// ================= محول التاريخ الهجري والميلادي الفلكي =================
class HijriCalendarHelper {
  static const List<String> hijriMonths = [
    'محرم',
    'صفر',
    'ربيع الأول',
    'ربيع الآخر',
    'جمادى الأولى',
    'جمادى الآخرة',
    'رجب',
    'شعبان',
    'رمضان',
    'شوال',
    'ذو القعدة',
    'ذو الحجة',
  ];

  static const List<String> dayNames = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static const List<String> gregorianMonths = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  static Map<String, dynamic> getFormattedDates(DateTime date) {
    int dayOfWeek = date.weekday;
    String dayName = dayNames[dayOfWeek - 1];

    DateTime adjDate = date.add(const Duration(days: 1));
    int d = adjDate.day;
    int m = adjDate.month;
    int y = adjDate.year;

    if (m < 3) {
      y -= 1;
      m += 12;
    }

    double a = (y / 100).floorToDouble();
    double b = 2 - a + (a / 4).floorToDouble();
    double jd =
        (365.25 * (y + 4716)).floorToDouble() +
        (30.6001 * (m + 1)).floorToDouble() +
        d +
        b -
        1524.5;

    double daysSinceEpoch = jd - 1948439.5;
    int cycle = (daysSinceEpoch / 10631).floor();
    int cDays = (daysSinceEpoch - cycle * 10631).floor();

    List<int> yearLengths = [
      354,
      355,
      354,
      354,
      355,
      354,
      355,
      354,
      354,
      355,
      354,
      354,
      355,
      354,
      354,
      355,
      354,
      355,
      354,
      354,
      355,
      354,
      354,
      355,
      354,
      355,
      354,
      354,
      355,
      354,
    ];

    int yInCycle = 0;
    while (yInCycle < 30 && cDays >= yearLengths[yInCycle]) {
      cDays -= yearLengths[yInCycle];
      yInCycle++;
    }

    int hYear = cycle * 30 + yInCycle + 1;
    bool isLeap = (yearLengths[yInCycle] == 355);

    List<int> monthLengths = [
      30,
      29,
      30,
      29,
      30,
      29,
      30,
      29,
      30,
      29,
      30,
      isLeap ? 30 : 29,
    ];

    int hMonth = 0;
    while (hMonth < 12 && cDays >= monthLengths[hMonth]) {
      cDays -= monthLengths[hMonth];
      hMonth++;
    }

    int hDay = cDays + 1;

    return {
      'dayName': dayName,
      'hijri': '$hDay ${hijriMonths[hMonth]} $hYear هـ',
      'gregorian':
          '${date.day} ${gregorianMonths[date.month - 1]} ${date.year} م',
    };
  }
}

// ================= قائمة المدن الجاهزة للاختيار اليدوي =================
class PresetCity {
  final String name;
  final double lat;
  final double lng;
  const PresetCity(this.name, this.lat, this.lng);
}

const List<PresetCity> kPresetCities = [
  PresetCity('عمّان، الأردن', 31.9539, 35.9106),
  PresetCity('الزرقاء، الأردن', 32.0608, 36.0942),
  PresetCity('إربد، الأردن', 32.5568, 35.8469),
  PresetCity('العقبة، الأردن', 29.5321, 35.0063),
  PresetCity('الكرك، الأردن', 31.1853, 35.7048),
  PresetCity('مكة المكرمة، السعودية', 21.3891, 39.8579),
  PresetCity('المدينة المنورة، السعودية', 24.4672, 39.6112),
  PresetCity('الرياض، السعودية', 24.7136, 46.6753),
  PresetCity('جدة، السعودية', 21.4858, 39.1925),
  PresetCity('القدس الشريف، فلسطين', 31.7683, 35.2137),
  PresetCity('القاهرة، مصر', 30.0444, 31.2357),
  PresetCity('دبي، الإمارات', 25.2048, 55.2708),
  PresetCity('مدينة الكويت، الكويت', 29.3759, 47.9774),
  PresetCity('الدوحة، قطر', 25.2854, 51.5310),
  PresetCity('بيروت، لبنان', 33.8938, 35.5018),
  PresetCity('دمشق، سوريا', 33.5138, 36.2765),
];

// ================= نموذج بيانات الإعدادات =================
class AppSettingsData {
  bool autoLocation;
  double savedLat;
  double savedLng;
  String locationLabel;
  String selectedMethod;
  String asrMethod;
  String athanMode;
  bool athanSound;
  bool vibration;
  int reminderMinutes;
  String selectedAthanVoice;
  bool headsUpNotification;
  bool stopWithVolumeButtons;
  bool stopWithShake;
  Map<String, int> prayerAdjustments;

  // إعدادات التخصيص لكل صلاة والإقامة والصامت التلقائي
  Map<String, int> prayerVolumes;
  Map<String, String> prayerVoices;
  Map<String, String> prayerModes;
  bool autoSilentEnabled;
  int autoSilentDuration;
  bool iqamaEnabled;
  Map<String, int> prayerIqamaMinutes;

  AppSettingsData({
    this.autoLocation = true,
    this.savedLat = 31.9539,
    this.savedLng = 35.9106,
    this.locationLabel = 'عمّان، الأردن',
    this.selectedMethod = 'تلقائي (مستحسن - حسب الدولة والموقع)',
    this.asrMethod = 'شافعي، مالكي، حنبلي (المعتمد في كافة الدول العربية)',
    this.athanMode = 'أذان كامل',
    this.athanSound = true,
    this.vibration = true,
    this.reminderMinutes = 10,
    this.selectedAthanVoice = 'أذان الحرم المكي (الشيخ علي ملا)',
    this.headsUpNotification = true,
    this.stopWithVolumeButtons = true,
    this.stopWithShake = false,
    Map<String, int>? adjustments,
    Map<String, int>? volumes,
    Map<String, String>? voices,
    Map<String, String>? modes,
    this.autoSilentEnabled = false,
    this.autoSilentDuration = 20,
    this.iqamaEnabled = true,
    Map<String, int>? iqamaMinutes,
  }) : prayerAdjustments =
           adjustments ??
           {
             'الفجر': 0,
             'الشروق': 0,
             'الظهر': 0,
             'العصر': 0,
             'المغرب': 0,
             'العشاء': 0,
           },
       prayerVolumes =
           volumes ??
           {
             'الفجر': 100,
             'الظهر': 100,
             'العصر': 100,
             'المغرب': 100,
             'العشاء': 100,
           },
       prayerVoices =
           voices ??
           {
             'الفجر': 'أذان الفجر (الصلاة خير من النوم)',
             'الظهر': 'أذان الحرم المكي (الشيخ علي ملا)',
             'العصر': 'أذان الحرم المكي (الشيخ علي ملا)',
             'المغرب': 'أذان الحرم المكي (الشيخ علي ملا)',
             'العشاء': 'أذان الحرم المكي (الشيخ علي ملا)',
           },
       prayerModes =
           modes ??
           {
             'الفجر': 'أذان كامل',
             'الظهر': 'أذان كامل',
             'العصر': 'أذان كامل',
             'المغرب': 'أذان كامل',
             'العشاء': 'أذان كامل',
           },
       prayerIqamaMinutes =
           iqamaMinutes ??
           {
             'الفجر': 25,
             'الظهر': 20,
             'العصر': 20,
             'المغرب': 10,
             'العشاء': 20,
           };

  static String normalizeMethodName(String? raw) {
    final s = raw ?? 'تلقائي (مستحسن - حسب الدولة والموقع)';
    if (s.contains('الأوقاف الأردنية') || s.contains('الأردن')) {
      return 'وزارة الأوقاف الأردنية (الأردن - فجر 18°، مغرب +5د، عشاء 18°)';
    } else if (s.contains('كراتشي')) {
      return 'جامعة العلوم الإسلامية بكراتشي (فجر 18° وعشاء 18°)';
    } else if (s.contains('أم القرى')) {
      return 'أم القرى - مكة المكرمة (السعودية ودول الخليج العربي - فجر 18.5° وعشاء 90 دقيقة)';
    } else if (s.contains('المصرية')) {
      return 'الهيئة المصرية العامة للمساحة (مصر، فلسطين، بلاد الشام - فجر 19.5° وعشاء 17.5°)';
    } else if (s.contains('الكويت')) {
      return 'تقويم دولة الكويت (الكويت - فجر 18° وعشاء 17.5°)';
    } else if (s.contains('الإمارات') || s.contains('دبي')) {
      return 'تقويم دولة الإمارات (دبي - فجر 18.2° وعشاء 18.2°)';
    } else if (s.contains('العالم الإسلامي')) {
      return 'رابطة العالم الإسلامي (الدول العربية والإسلامية - فجر 18° وعشاء 17°)';
    }
    return 'تلقائي (مستحسن - حسب الدولة والموقع)';
  }

  Map<String, dynamic> toJson() => {
    'autoLocation': autoLocation,
    'savedLat': savedLat,
    'savedLng': savedLng,
    'locationLabel': locationLabel,
    'selectedMethod': selectedMethod,
    'asrMethod': asrMethod,
    'athanMode': athanMode,
    'athanSound': athanSound,
    'vibration': vibration,
    'reminderMinutes': reminderMinutes,
    'selectedAthanVoice': selectedAthanVoice,
    'headsUpNotification': headsUpNotification,
    'stopWithVolumeButtons': stopWithVolumeButtons,
    'stopWithShake': stopWithShake,
    'prayerAdjustments': prayerAdjustments,
    'prayerVolumes': prayerVolumes,
    'prayerVoices': prayerVoices,
    'prayerModes': prayerModes,
    'autoSilentEnabled': autoSilentEnabled,
    'autoSilentDuration': autoSilentDuration,
    'iqamaEnabled': iqamaEnabled,
    'prayerIqamaMinutes': prayerIqamaMinutes,
  };

  factory AppSettingsData.fromJson(Map<String, dynamic> json) {
    Map<String, int> adj = {
      'الفجر': 0,
      'الشروق': 0,
      'الظهر': 0,
      'العصر': 0,
      'المغرب': 0,
      'العشاء': 0,
    };
    if (json['prayerAdjustments'] != null) {
      final raw = json['prayerAdjustments'] as Map<String, dynamic>;
      raw.forEach((k, v) {
        adj[k] = (v as num).toInt();
      });
    }

    Map<String, int> vols = {
      'الفجر': 100,
      'الظهر': 100,
      'العصر': 100,
      'المغرب': 100,
      'العشاء': 100,
    };
    if (json['prayerVolumes'] != null) {
      final raw = json['prayerVolumes'] as Map<String, dynamic>;
      raw.forEach((k, v) {
        vols[k] = (v as num).toInt();
      });
    }

    Map<String, String> vcs = {
      'الفجر': 'أذان الفجر (الصلاة خير من النوم)',
      'الظهر': 'أذان الحرم المكي (الشيخ علي ملا)',
      'العصر': 'أذان الحرم المكي (الشيخ علي ملا)',
      'المغرب': 'أذان الحرم المكي (الشيخ علي ملا)',
      'العشاء': 'أذان الحرم المكي (الشيخ علي ملا)',
    };
    if (json['prayerVoices'] != null) {
      final raw = json['prayerVoices'] as Map<String, dynamic>;
      raw.forEach((k, v) {
        vcs[k] = v.toString();
      });
    }

    Map<String, String> mds = {
      'الفجر': 'أذان كامل',
      'الظهر': 'أذان كامل',
      'العصر': 'أذان كامل',
      'المغرب': 'أذان كامل',
      'العشاء': 'أذان كامل',
    };
    if (json['prayerModes'] != null) {
      final raw = json['prayerModes'] as Map<String, dynamic>;
      raw.forEach((k, v) {
        mds[k] = v.toString();
      });
    }

    Map<String, int> iqama = {
      'الفجر': 25,
      'الظهر': 20,
      'العصر': 20,
      'المغرب': 10,
      'العشاء': 20,
    };
    if (json['prayerIqamaMinutes'] != null) {
      final raw = json['prayerIqamaMinutes'] as Map<String, dynamic>;
      raw.forEach((k, v) {
        iqama[k] = (v as num).toInt();
      });
    }

    return AppSettingsData(
      autoLocation: json['autoLocation'] ?? true,
      savedLat: (json['savedLat'] as num?)?.toDouble() ?? 31.9539,
      savedLng: (json['savedLng'] as num?)?.toDouble() ?? 35.9106,
      locationLabel: (json['locationLabel'] as String?)?.isNotEmpty == true
          ? json['locationLabel'] as String
          : 'عمّان، الأردن',
      selectedMethod: normalizeMethodName(json['selectedMethod'] as String?),
      asrMethod: json['asrMethod'] ?? 'شافعي، مالكي، حنبلي (المعتمد في كافة الدول العربية)',
      athanMode: json['athanMode'] ?? 'أذان كامل',
      athanSound: json['athanSound'] ?? true,
      vibration: json['vibration'] ?? true,
      reminderMinutes: json['reminderMinutes'] ?? 10,
      selectedAthanVoice: json['selectedAthanVoice'] ?? 'أذان الحرم المكي (الشيخ علي ملا)',
      headsUpNotification: json['headsUpNotification'] ?? true,
      stopWithVolumeButtons: json['stopWithVolumeButtons'] ?? true,
      stopWithShake: json['stopWithShake'] ?? false,
      adjustments: adj,
      volumes: vols,
      voices: vcs,
      modes: mds,
      autoSilentEnabled: json['autoSilentEnabled'] ?? false,
      autoSilentDuration: json['autoSilentDuration'] ?? 20,
      iqamaEnabled: json['iqamaEnabled'] ?? true,
      iqamaMinutes: iqama,
    );
  }

  Future<void> saveToPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('salati_saved_settings', jsonEncode(toJson()));
      debugPrint('Settings successfully saved to permanent storage');
    } catch (e) {
      debugPrint('Error saving settings to prefs: $e');
    }
  }

  static Future<AppSettingsData> loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = prefs.getString('salati_saved_settings');
      if (str != null && str.isNotEmpty) {
        final map = jsonDecode(str) as Map<String, dynamic>;
        debugPrint('Settings successfully loaded from permanent storage');
        return AppSettingsData.fromJson(map);
      }
    } catch (e) {
      debugPrint('Error loading settings from prefs: $e');
    }
    return AppSettingsData();
  }
}


// ================= أيقونات أوقات الصلاة بتصميم احترافي يعكس طابع كل وقت =================
Widget buildPrayerAtmosphereBadge(String prayerName, {bool isHighlighted = false, double size = 40}) {
  List<Color> gradientColors;
  Color iconColor;
  Color borderColor;
  Color glowColor;
  IconData iconData;

  switch (prayerName) {
    case 'الفجر':
      gradientColors = [const Color(0xFF0A192F), const Color(0xFF172A45), const Color(0xFF1F4068)];
      iconColor = const Color(0xFF81D4FA);
      borderColor = const Color(0xFF4FC3F7).withValues(alpha: isHighlighted ? 0.9 : 0.45);
      glowColor = const Color(0xFF0288D1).withValues(alpha: isHighlighted ? 0.5 : 0.2);
      iconData = Icons.nightlight_round;
      break;
    case 'الشروق':
      gradientColors = [const Color(0xFFE65100), const Color(0xFFFF9800), const Color(0xFFFFD54F)];
      iconColor = const Color(0xFFFFFDE7);
      borderColor = const Color(0xFFFFD54F).withValues(alpha: isHighlighted ? 0.95 : 0.55);
      glowColor = const Color(0xFFFF8F00).withValues(alpha: isHighlighted ? 0.55 : 0.25);
      iconData = Icons.wb_twilight_rounded;
      break;
    case 'الظهر':
      gradientColors = [const Color(0xFF0277BD), const Color(0xFF039BE5), const Color(0xFF4FC3F7)];
      iconColor = const Color(0xFFFFEE58);
      borderColor = const Color(0xFFFFF176).withValues(alpha: isHighlighted ? 0.95 : 0.55);
      glowColor = const Color(0xFFFBC02D).withValues(alpha: isHighlighted ? 0.55 : 0.25);
      iconData = Icons.wb_sunny_rounded;
      break;
    case 'العصر':
      gradientColors = [const Color(0xFFBF360C), const Color(0xFFE64A19), const Color(0xFFFF8A65)];
      iconColor = const Color(0xFFFFE082);
      borderColor = const Color(0xFFFFAB91).withValues(alpha: isHighlighted ? 0.95 : 0.55);
      glowColor = const Color(0xFFE64A19).withValues(alpha: isHighlighted ? 0.55 : 0.25);
      iconData = Icons.light_mode_rounded;
      break;
    case 'المغرب':
      gradientColors = [const Color(0xFF4A148C), const Color(0xFFAD1457), const Color(0xFFF4511E)];
      iconColor = const Color(0xFFFFE082);
      borderColor = const Color(0xFFFF8A80).withValues(alpha: isHighlighted ? 0.95 : 0.55);
      glowColor = const Color(0xFFC2185B).withValues(alpha: isHighlighted ? 0.55 : 0.25);
      iconData = Icons.wb_twilight;
      break;
    case 'العشاء':
    default:
      gradientColors = [const Color(0xFF030814), const Color(0xFF0D1B2A), const Color(0xFF1B263B)];
      iconColor = const Color(0xFFE1BEE7);
      borderColor = const Color(0xFF7986CB).withValues(alpha: isHighlighted ? 0.85 : 0.4);
      glowColor = const Color(0xFF3949AB).withValues(alpha: isHighlighted ? 0.5 : 0.2);
      iconData = Icons.dark_mode_rounded;
      break;
  }

  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: gradientColors,
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(size * 0.3),
      border: Border.all(
        color: borderColor,
        width: isHighlighted ? 1.6 : 1.0,
      ),
      boxShadow: [
        BoxShadow(
          color: glowColor,
          blurRadius: isHighlighted ? 10 : 6,
          spreadRadius: isHighlighted ? 1.5 : 0.5,
        ),
      ],
    ),
    child: Center(
      child: Icon(
        iconData,
        color: iconColor,
        size: size * 0.55,
      ),
    ),
  );
}

// ================= حاسبة المواقيت الفلكية الدقيقة + مزامنة AlAdhan API =================

class PrayerTimesCalculator {
  static double degToRad(double d) => d * math.pi / 180.0;
  static double radToDeg(double r) => r * 180.0 / math.pi;

  static double fixAngle(double a) {
    a = a - 360.0 * (a / 360.0).floor();
    return a < 0 ? a + 360.0 : a;
  }

  static double fixHour(double a) {
    a = a - 24.0 * (a / 24.0).floor();
    return a < 0 ? a + 24.0 : a;
  }

  static String resolveEffectiveMethod(
    String method,
    double latitude,
    double longitude,
  ) {
    if (!method.startsWith('تلقائي')) {
      return method;
    }
    // 1. الأردن: وزارة الأوقاف والشؤون والمقدسات الإسلامية (فجر 18°، مغرب +5د، عشاء 18°)
    if (longitude >= 34.8 &&
        longitude <= 39.4 &&
        latitude >= 29.1 &&
        latitude <= 33.4) {
      return 'الأوقاف الأردنية';
    }
    // 2. دولة الكويت
    if (latitude >= 28.5 &&
        latitude <= 30.5 &&
        longitude >= 46.5 &&
        longitude <= 48.5) {
      return 'الكويت';
    }
    // 3. دولة الإمارات العربية المتحدة
    if (latitude >= 22.5 &&
        latitude <= 26.5 &&
        longitude >= 51.5 &&
        longitude <= 56.5) {
      return 'الإمارات';
    }
    // 4. جمهورية مصر العربية
    if (longitude >= 24.7 &&
        longitude <= 34.8 &&
        latitude >= 22.0 &&
        latitude <= 31.7) {
      return 'المصرية';
    }
    // 5. فلسطين ولبنان وسوريا
    if (longitude >= 34.2 &&
        longitude <= 42.4 &&
        latitude >= 31.2 &&
        latitude <= 37.3) {
      return 'المصرية';
    }
    // 6. المملكة العربية السعودية ودول الخليج واليمن
    if (latitude >= 12.0 &&
        latitude <= 32.5 &&
        longitude >= 34.5 &&
        longitude <= 60.0) {
      return 'أم القرى';
    }
    return 'العالم الإسلامي';
  }

  static int aladhanMethodId(String effectiveMethod) {
    if (effectiveMethod.contains('الأوقاف الأردنية') ||
        effectiveMethod.contains('الأردن')) {
      return 23; // Ministry of Awqaf, Islamic Affairs and Holy Places, Jordan
    } else if (effectiveMethod.contains('كراتشي')) {
      return 1; // University of Islamic Sciences, Karachi
    } else if (effectiveMethod.contains('أم القرى')) {
      return 4; // Umm Al-Qura University, Makkah
    } else if (effectiveMethod.contains('المصرية')) {
      return 5; // Egyptian General Authority of Survey
    } else if (effectiveMethod.contains('الكويت')) {
      return 9; // Kuwait
    } else if (effectiveMethod.contains('الإمارات') ||
        effectiveMethod.contains('دبي')) {
      return 16; // Dubai
    } else if (effectiveMethod.contains('العالم الإسلامي')) {
      return 3; // Muslim World League
    }
    return 23;
  }

  static String shortMethodLabel(String effectiveMethod) {
    if (effectiveMethod.contains('الأوقاف الأردنية') ||
        effectiveMethod.contains('الأردن')) {
      return 'وزارة الأوقاف الأردنية';
    } else if (effectiveMethod.contains('كراتشي')) {
      return 'جامعة كراتشي';
    } else if (effectiveMethod.contains('أم القرى')) {
      return 'أم القرى - مكة';
    } else if (effectiveMethod.contains('المصرية')) {
      return 'الهيئة المصرية';
    } else if (effectiveMethod.contains('الكويت')) {
      return 'تقويم الكويت';
    } else if (effectiveMethod.contains('الإمارات') ||
        effectiveMethod.contains('دبي')) {
      return 'تقويم الإمارات';
    } else if (effectiveMethod.contains('العالم الإسلامي')) {
      return 'رابطة العالم الإسلامي';
    }
    return effectiveMethod;
  }

  static ({double dec, double eqt}) _sunPosition(double jd) {
    final dDays = jd - 2451545.0;
    final g = fixAngle(357.529 + 0.98560028 * dDays);
    final q = fixAngle(280.459 + 0.98564736 * dDays);
    final l = fixAngle(
      q + 1.915 * math.sin(degToRad(g)) + 0.020 * math.sin(degToRad(2 * g)),
    );
    final e = 23.439 - 0.00000036 * dDays;
    final dec = radToDeg(
      math.asin(math.sin(degToRad(e)) * math.sin(degToRad(l))),
    );
    final ra =
        fixAngle(
          radToDeg(
            math.atan2(
              math.cos(degToRad(e)) * math.sin(degToRad(l)),
              math.cos(degToRad(l)),
            ),
          ),
        ) /
        15.0;

    double eqt = (q / 15.0) - ra;
    if (eqt > 12) eqt -= 24;
    if (eqt < -12) eqt += 24;
    return (dec: dec, eqt: eqt);
  }

  static Map<String, DateTime> calculate({
    required DateTime date,
    required double latitude,
    required double longitude,
    required double timezone,
    required String method,
    required String asrMethod,
    required Map<String, int> adjustments,
  }) {
    double fajrAngle = 18.0;
    double ishaAngle = 18.0;
    bool ishaFixedMinutes = false;
    double ishaIntervalMinutes = 90.0;
    double maghribOffsetMinutes = 0.0;

    final effectiveMethod = resolveEffectiveMethod(method, latitude, longitude);

    if (effectiveMethod.contains('الأوقاف الأردنية') ||
        effectiveMethod.contains('الأردن')) {
      // وزارة الأوقاف الأردنية (Method 23): فجر 18°، مغرب +5 دقائق بعد الغروب، عشاء 18°
      fajrAngle = 18.0;
      ishaAngle = 18.0;
      maghribOffsetMinutes = 5.0;
    } else if (effectiveMethod.contains('كراتشي')) {
      fajrAngle = 18.0;
      ishaAngle = 18.0;
    } else if (effectiveMethod.contains('أم القرى')) {
      fajrAngle = 18.5;
      ishaFixedMinutes = true;
      ishaIntervalMinutes = 90.0;
    } else if (effectiveMethod.contains('الإمارات') ||
        effectiveMethod.contains('دبي')) {
      fajrAngle = 18.2;
      ishaAngle = 18.2;
    } else if (effectiveMethod.contains('الكويت')) {
      fajrAngle = 18.0;
      ishaAngle = 17.5;
    } else if (effectiveMethod.contains('المصرية')) {
      fajrAngle = 19.5;
      ishaAngle = 17.5;
    } else if (effectiveMethod.contains('العالم الإسلامي')) {
      fajrAngle = 18.0;
      ishaAngle = 17.0;
    }

    int y = date.year;
    int m = date.month;
    int d = date.day;
    if (m <= 2) {
      y -= 1;
      m += 12;
    }
    final a = (y / 100).floorToDouble();
    final b = 2 - a + (a / 4).floorToDouble();
    final jdBase =
        (365.25 * (y + 4716)).floorToDouble() +
        (30.6001 * (m + 1)).floorToDouble() +
        d +
        b -
        1524.5 -
        (timezone / 24.0);

    double? hourAngle(double angle, double dec) {
      final latRad = degToRad(latitude);
      final decRad = degToRad(dec);
      final cosH =
          (math.sin(degToRad(angle)) - math.sin(latRad) * math.sin(decRad)) /
          (math.cos(latRad) * math.cos(decRad));
      if (cosH > 1.0 || cosH < -1.0) return null;
      return radToDeg(math.acos(cosH)) / 15.0;
    }

    final shadowFactor = asrMethod.contains('حنفي') ? 2.0 : 1.0;

    // حساب تكراري (2 passes) لموقع الشمس بدقة عند وقت كل صلاة لمطابقة AlAdhan و PrayTimes بالدقيقة
    double tFajr = 5.0 / 24.0;
    double tSunrise = 6.0 / 24.0;
    double tDhuhr = 12.0 / 24.0;
    double tAsr = 13.0 / 24.0;
    double tMaghrib = 18.0 / 24.0;
    double tIsha = 18.0 / 24.0;

    double fajr = 5.0;
    double sunrise = 6.0;
    double noon = 12.0;
    double asr = 15.0;
    double sunset = 18.0;
    double maghrib = 18.0;
    double isha = 19.5;

    for (int iter = 0; iter < 2; iter++) {
      final sDhuhr = _sunPosition(jdBase + tDhuhr);
      noon = fixHour(12.0 + timezone - (longitude / 15.0) - sDhuhr.eqt);

      final sFajr = _sunPosition(jdBase + tFajr);
      final noonF = fixHour(12.0 + timezone - (longitude / 15.0) - sFajr.eqt);
      fajr = noonF - (hourAngle(-fajrAngle, sFajr.dec) ?? 6.0);

      final sSunrise = _sunPosition(jdBase + tSunrise);
      final noonS = fixHour(12.0 + timezone - (longitude / 15.0) - sSunrise.eqt);
      sunrise = noonS - (hourAngle(-0.833, sSunrise.dec) ?? 6.0);

      final sAsr = _sunPosition(jdBase + tAsr);
      final noonA = fixHour(12.0 + timezone - (longitude / 15.0) - sAsr.eqt);
      final asrAlt = radToDeg(
        math.atan(
          1.0 / (shadowFactor + math.tan(degToRad((latitude - sAsr.dec).abs()))),
        ),
      );
      asr = noonA + (hourAngle(asrAlt, sAsr.dec) ?? 3.0);

      final sMaghrib = _sunPosition(jdBase + tMaghrib);
      final noonM = fixHour(12.0 + timezone - (longitude / 15.0) - sMaghrib.eqt);
      sunset = noonM + (hourAngle(-0.833, sMaghrib.dec) ?? 6.0);
      maghrib = sunset + (maghribOffsetMinutes / 60.0);

      if (ishaFixedMinutes) {
        isha = sunset + (ishaIntervalMinutes / 60.0);
      } else {
        final sIsha = _sunPosition(jdBase + tIsha);
        final noonI = fixHour(12.0 + timezone - (longitude / 15.0) - sIsha.eqt);
        isha = noonI + (hourAngle(-ishaAngle, sIsha.dec) ?? 6.0);
      }

      tFajr = fajr / 24.0;
      tSunrise = sunrise / 24.0;
      tDhuhr = noon / 24.0;
      tAsr = asr / 24.0;
      tMaghrib = sunset / 24.0;
      tIsha = isha / 24.0;
    }

    DateTime toDate(double hours, String name) {
      final totalMinutes = (hours * 60.0).round();
      final adj = adjustments[name] ?? 0;
      return DateTime(date.year, date.month, date.day)
          .add(Duration(minutes: totalMinutes + adj));
    }

    return {
      'الفجر': toDate(fajr, 'الفجر'),
      'الشروق': toDate(sunrise, 'الشروق'),
      'الظهر': toDate(noon, 'الظهر'),
      'العصر': toDate(asr, 'العصر'),
      'المغرب': toDate(maghrib, 'المغرب'),
      'العشاء': toDate(isha, 'العشاء'),
    };
  }
}

class AladhanCalendarService {
  AladhanCalendarService._();
  static final AladhanCalendarService instance = AladhanCalendarService._();

  // key: "YYYY-MM|lat2|lng2|methodId" -> {"YYYY-MM-DD": {"الفجر": "HH:mm", ...}}
  final Map<String, Map<String, Map<String, String>>> _memoryCache = {};
  final Set<String> _inFlight = {};

  String _cacheKey(int year, int month, double lat, double lng, int methodId) {
    return '$year-${month.toString().padLeft(2, '0')}|${lat.toStringAsFixed(2)}|${lng.toStringAsFixed(2)}|$methodId';
  }

  String _dayKey(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Map<String, DateTime>? getCachedDayTimings({
    required DateTime date,
    required double lat,
    required double lng,
    required String method,
    required Map<String, int> adjustments,
  }) {
    final effective = PrayerTimesCalculator.resolveEffectiveMethod(method, lat, lng);
    final methodId = PrayerTimesCalculator.aladhanMethodId(effective);
    final key = _cacheKey(date.year, date.month, lat, lng, methodId);
    final monthData = _memoryCache[key];
    if (monthData == null) return null;
    final raw = monthData[_dayKey(date)];
    if (raw == null) return null;

    DateTime? parseHm(String? s, String name) {
      if (s == null) return null;
      final m = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(s);
      if (m == null) return null;
      final h = int.tryParse(m.group(1) ?? '');
      final min = int.tryParse(m.group(2) ?? '');
      if (h == null || min == null) return null;
      final adj = adjustments[name] ?? 0;
      return DateTime(date.year, date.month, date.day, h, min)
          .add(Duration(minutes: adj));
    }

    final fajr = parseHm(raw['الفجر'], 'الفجر');
    final sunrise = parseHm(raw['الشروق'], 'الشروق');
    final dhuhr = parseHm(raw['الظهر'], 'الظهر');
    final asr = parseHm(raw['العصر'], 'العصر');
    final maghrib = parseHm(raw['المغرب'], 'المغرب');
    final isha = parseHm(raw['العشاء'], 'العشاء');

    if (fajr == null ||
        sunrise == null ||
        dhuhr == null ||
        asr == null ||
        maghrib == null ||
        isha == null) {
      return null;
    }

    return {
      'الفجر': fajr,
      'الشروق': sunrise,
      'الظهر': dhuhr,
      'العصر': asr,
      'المغرب': maghrib,
      'العشاء': isha,
    };
  }

  Future<bool> syncMonthTimings({
    required DateTime date,
    required double lat,
    required double lng,
    required String method,
    bool forceNetwork = false,
  }) async {
    final effective = PrayerTimesCalculator.resolveEffectiveMethod(method, lat, lng);
    final methodId = PrayerTimesCalculator.aladhanMethodId(effective);
    final key = _cacheKey(date.year, date.month, lat, lng, methodId);
    final prefKey = 'salati_aladhan_cal_$key';

    if (!forceNetwork && _memoryCache.containsKey(key)) {
      return false;
    }

    if (!forceNetwork) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final cached = prefs.getString(prefKey);
        if (cached != null && cached.isNotEmpty) {
          final decoded = jsonDecode(cached) as Map<String, dynamic>;
          final parsed = <String, Map<String, String>>{};
          decoded.forEach((dayK, val) {
            if (val is Map) {
              parsed[dayK] = val.map((k, v) => MapEntry(k.toString(), v.toString()));
            }
          });
          if (parsed.isNotEmpty) {
            _memoryCache[key] = parsed;
            return true;
          }
        }
      } catch (_) {}
    }

    if (_inFlight.contains(key)) return false;
    _inFlight.add(key);

    try {
      final uri = Uri.parse(
        'https://api.aladhan.com/v1/calendar/${date.year}/${date.month}'
        '?latitude=${lat.toStringAsFixed(4)}&longitude=${lng.toStringAsFixed(4)}'
        '&method=$methodId&school=0',
      );
      final res = await http.get(
        uri,
        headers: {'User-Agent': 'Salati-App/$currentAppVersion'},
      ).timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final dataList = body['data'];
        if (dataList is List) {
          final monthMap = <String, Map<String, String>>{};
          for (final item in dataList) {
            if (item is! Map<String, dynamic>) continue;
            final timings = item['timings'] as Map<String, dynamic>?;
            final dateObj = item['date'] as Map<String, dynamic>?;
            final greg = dateObj?['gregorian'] as Map<String, dynamic>?;
            final dayStr = (greg?['day'] ?? '').toString().padLeft(2, '0');
            final monthObj = greg?['month'] as Map<String, dynamic>?;
            final monthNum = (monthObj?['number'] ?? date.month).toString().padLeft(2, '0');
            final yearStr = (greg?['year'] ?? date.year).toString();
            if (timings == null || dayStr.isEmpty) continue;

            final dKey = '$yearStr-$monthNum-$dayStr';
            monthMap[dKey] = {
              'الفجر': (timings['Fajr'] ?? '').toString(),
              'الشروق': (timings['Sunrise'] ?? '').toString(),
              'الظهر': (timings['Dhuhr'] ?? '').toString(),
              'العصر': (timings['Asr'] ?? '').toString(),
              'المغرب': (timings['Maghrib'] ?? '').toString(),
              'العشاء': (timings['Isha'] ?? '').toString(),
            };
          }

          if (monthMap.isNotEmpty) {
            _memoryCache[key] = monthMap;
            try {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString(prefKey, jsonEncode(monthMap));
            } catch (_) {}
            return true;
          }
        }
      }
    } catch (e) {
      debugPrint('AlAdhan sync fallback to offline astronomical calculator: $e');
    } finally {
      _inFlight.remove(key);
    }
    return false;
  }
}

// ================= التطبيق الأساسي =================
class SalatiApp extends StatelessWidget {
  const SalatiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'صلاتي',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F4C5C),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const PrayerTimesScreen(),
    );
  }
}

class PrayerTimesScreen extends StatefulWidget {
  const PrayerTimesScreen({super.key});

  @override
  State<PrayerTimesScreen> createState() => _PrayerTimesScreenState();
}

class _PrayerTimesScreenState extends State<PrayerTimesScreen> {
  late AppSettingsData settings;
  Timer? _ticker;
  DateTime _now = DateTime.now();
  int _lastScheduledDay = -1;
  bool _usingOfficialApiTimes = false;

  @override
  void initState() {
    super.initState();
    settings = AppSettingsData();
    _loadSavedSettings();
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      final current = DateTime.now();
      setState(() {
        _now = current;
      });
      if (_lastScheduledDay != -1 && _lastScheduledDay != current.day) {
        _lastScheduledDay = current.day;
        _syncTimingsAndSchedule();
      }
    });
  }

  Future<void> _loadSavedSettings() async {
    final loaded = await AppSettingsData.loadFromPrefs();
    if (mounted) {
      setState(() {
        settings = loaded;
      });
    } else {
      settings = loaded;
    }
    _lastScheduledDay = DateTime.now().day;
    _scheduleUpcomingNotifications();
    await _syncTimingsAndSchedule();
    if (settings.autoLocation) {
      await _refreshGpsLocationSilently();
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

      final moved = (pos.latitude - settings.savedLat).abs() > 0.01 ||
          (pos.longitude - settings.savedLng).abs() > 0.01;

      if (moved || settings.locationLabel.isEmpty) {
        final nearestName = _resolveFriendlyLocationLabel(pos.latitude, pos.longitude);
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
      debugPrint('GPS location check skipped: $e');
    }
  }

  static String _resolveFriendlyLocationLabel(double lat, double lng) {
    PresetCity? closest;
    double minDist = double.infinity;
    for (final city in kPresetCities) {
      final dLat = lat - city.lat;
      final dLng = lng - city.lng;
      final dist = math.sqrt(dLat * dLat + dLng * dLng);
      if (dist < minDist) {
        minDist = dist;
        closest = city;
      }
    }
    if (closest != null && minDist < 0.45) {
      return '${closest.name} (GPS)';
    }
    return 'موقعك الحالي (${lat.toStringAsFixed(2)}, ${lng.toStringAsFixed(2)})';
  }

  Future<void> _syncTimingsAndSchedule({bool forceNetwork = false}) async {
    final now = DateTime.now();
    final updatedCurrent = await AladhanCalendarService.instance.syncMonthTimings(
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

    final hasApi = AladhanCalendarService.instance.getCachedDayTimings(
          date: now,
          lat: settings.savedLat,
          lng: settings.savedLng,
          method: settings.selectedMethod,
          adjustments: settings.prayerAdjustments,
        ) !=
        null;

    if (mounted) {
      setState(() {
        _usingOfficialApiTimes = hasApi;
      });
    }
    if (updatedCurrent || forceNetwork || hasApi) {
      _scheduleUpcomingNotifications();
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
    if (cached != null) {
      return cached;
    }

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

  void _scheduleUpcomingNotifications() {
    final mainPrayers = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];
    final List<ScheduledPrayer> list = [];
    int idCounter = 1;
    final now = DateTime.now();

    // جدولة مواقيت الصلوات للأيام السبعة القادمة بالكامل عبر النظام الموحد
    for (int day = 0; day < 7; day++) {
      final targetDate = now.add(Duration(days: day));
      final times = _getPrayerTimesFor(targetDate);

      for (final name in mainPrayers) {
        final pTime = times[name];
        if (pTime != null && pTime.isAfter(now)) {
          final pVolume = settings.prayerVolumes[name] ?? 100;
          final pVoice = settings.prayerVoices[name] ?? settings.selectedAthanVoice;
          final pMode = settings.prayerModes[name] ?? settings.athanMode;
          final pSilent = settings.autoSilentEnabled ? settings.autoSilentDuration : 0;
          final pIqama = settings.iqamaEnabled ? (settings.prayerIqamaMinutes[name] ?? 20) : 0;

          list.add(ScheduledPrayer(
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
          ));
        }
      }
    }

    NotificationService().schedulePrayersList(list);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _formatTime12(DateTime dt) {
    int h = dt.hour;
    int m = dt.minute;
    String period = h >= 12 ? 'PM' : 'AM';
    int h12 = h % 12;
    if (h12 == 0) h12 = 12;
    return '${h12.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')} $period';
  }

  String _formatDuration(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    int hours = d.inHours;
    int minutes = d.inMinutes.remainder(60);
    int seconds = d.inSeconds.remainder(60);
    return '${two(hours)}:${two(minutes)}:${two(seconds)}';
  }

  @override
  Widget build(BuildContext context) {
    final todayTimes = _getPrayerTimesFor(_now);

    final tomorrow = _now.add(const Duration(days: 1));
    final tomorrowTimes = _getPrayerTimesFor(tomorrow);
    final tomorrowFajr = tomorrowTimes['الفجر']!;

    final mainPrayers = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];

    bool isIn15MinWindow = false;
    String activePrayerName = '';
    Duration elapsedSinceAzan = Duration.zero;

    for (final name in mainPrayers) {
      final pTime = todayTimes[name]!;
      final diff = _now.difference(pTime);
      final iqamaMinutes = settings.iqamaEnabled ? (settings.prayerIqamaMinutes[name] ?? 20) : 15;
      final windowDuration = Duration(minutes: math.max(15, iqamaMinutes + 2));
      if (!diff.isNegative && diff < windowDuration) {
        isIn15MinWindow = true;
        activePrayerName = name;
        elapsedSinceAzan = diff;
        break;
      }
    }

    String nextPrayerName = '';
    Duration remainingToNext = Duration.zero;

    if (!isIn15MinWindow) {
      if (_now.isBefore(todayTimes['الفجر']!)) {
        nextPrayerName = 'الفجر';
        remainingToNext = todayTimes['الفجر']!.difference(_now);
      } else if (_now.isBefore(todayTimes['الشروق']!)) {
        nextPrayerName = 'الشروق';
        remainingToNext = todayTimes['الشروق']!.difference(_now);
      } else if (_now.isBefore(todayTimes['الظهر']!)) {
        nextPrayerName = 'الظهر';
        remainingToNext = todayTimes['الظهر']!.difference(_now);
      } else if (_now.isBefore(todayTimes['العصر']!)) {
        nextPrayerName = 'العصر';
        remainingToNext = todayTimes['العصر']!.difference(_now);
      } else if (_now.isBefore(todayTimes['المغرب']!)) {
        nextPrayerName = 'المغرب';
        remainingToNext = todayTimes['المغرب']!.difference(_now);
      } else if (_now.isBefore(todayTimes['العشاء']!)) {
        nextPrayerName = 'العشاء';
        remainingToNext = todayTimes['العشاء']!.difference(_now);
      } else {
        nextPrayerName = 'الفجر (غداً)';
        remainingToNext = tomorrowFajr.difference(_now);
      }
    }

    final dateInfo = HijriCalendarHelper.getFormattedDates(_now);

    // تم استبدال الرموز النصية بأيقونات فلكية متدرجة تعكس طابع كل وقت بدقة

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF020914),
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(
            image: DecorationImage(
              image: const AssetImage('assets/bg.jpg'),
              fit: BoxFit.cover,
              colorFilter: ColorFilter.mode(
                Colors.black.withValues(alpha: 0.60),
                BlendMode.darken,
              ),
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const SizedBox(width: 48),
                        const Text(
                          'صلاتي',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.settings,
                            color: Colors.white,
                            size: 26,
                          ),
                          onPressed: () async {
                            final previousAutoLoc = settings.autoLocation;
                            final previousLat = settings.savedLat;
                            final previousLng = settings.savedLng;
                            final previousMethod = settings.selectedMethod;

                            final updated =
                                await Navigator.push<AppSettingsData>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => SettingsScreen(
                                      initialSettings: settings,
                                      onSettingsChanged: (liveSettings) {
                                        if (!mounted) return;
                                        setState(() {
                                          settings = AppSettingsData.fromJson(
                                            liveSettings.toJson(),
                                          );
                                        });
                                        _scheduleUpcomingNotifications();
                                      },
                                    ),
                                  ),
                                );

                            // حتى لو أُغلقت شاشة الإعدادات بأي طريقة، نعيد تحميل الإعدادات المحفوظة ونطبّقها فوراً
                            final effectiveSettings =
                                updated ?? await AppSettingsData.loadFromPrefs();
                            if (!mounted) return;

                            setState(() {
                              settings = AppSettingsData.fromJson(
                                effectiveSettings.toJson(),
                              );
                            });
                            await settings.saveToPrefs();
                            _scheduleUpcomingNotifications();

                            final needsApiSync =
                                (settings.savedLat - previousLat).abs() > 0.001 ||
                                (settings.savedLng - previousLng).abs() > 0.001 ||
                                settings.selectedMethod != previousMethod ||
                                !_usingOfficialApiTimes;

                            if (needsApiSync) {
                              await _syncTimingsAndSchedule(forceNetwork: true);
                            }
                            if (settings.autoLocation &&
                                (!previousAutoLoc || needsApiSync)) {
                              await _refreshGpsLocationSilently();
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 5),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 18,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isIn15MinWindow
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
                        color: isIn15MinWindow
                            ? Colors.greenAccent.withValues(alpha: 0.4)
                            : Colors.white12,
                        width: isIn15MinWindow ? 1.5 : 1,
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          isIn15MinWindow
                              ? 'حان الآن موعد الأذان'
                              : 'الصلاة القادمة',
                          style: TextStyle(
                            fontSize: 15,
                            color: isIn15MinWindow
                                ? Colors.greenAccent
                                : Colors.white70,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isIn15MinWindow ? activePrayerName : nextPrayerName,
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: Colors.amber,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isIn15MinWindow
                              ? 'مضى على الأذان ${_formatDuration(elapsedSinceAzan)}'
                              : 'متبقي ${_formatDuration(remainingToNext)}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        if (isIn15MinWindow && settings.iqamaEnabled && activePrayerName != 'الشروق') ...[
                          const SizedBox(height: 6),
                          Builder(
                            builder: (context) {
                              final iqamaMins = settings.prayerIqamaMinutes[activePrayerName] ?? 20;
                              final totalIqamaSec = iqamaMins * 60;
                              final remainingIqamaSec = totalIqamaSec - elapsedSinceAzan.inSeconds;
                              if (remainingIqamaSec > 0) {
                                return Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.black45,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.5)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.timer, color: Colors.amberAccent, size: 16),
                                      const SizedBox(width: 6),
                                      Text(
                                        'متبقي على الإقامة: ${_formatDuration(Duration(seconds: remainingIqamaSec))}',
                                        style: const TextStyle(
                                          color: Colors.amberAccent,
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              } else {
                                return Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF1B5E20).withValues(alpha: 0.7),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.greenAccent),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.mosque, color: Colors.greenAccent, size: 16),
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
                              }
                            },
                          ),
                        ],
                        if (isIn15MinWindow && settings.autoSilentEnabled) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.redAccent.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.volume_off, color: Colors.redAccent, size: 14),
                                SizedBox(width: 4),
                                Text(
                                  'الوضع الصامت التلقائي مفعّل (DND)',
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
                                    _usingOfficialApiTimes
                                        ? Icons.verified
                                        : Icons.location_on,
                                    color: _usingOfficialApiTimes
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
                  const SizedBox(height: 16),

                  Expanded(
                    child: ListView(
                      children: todayTimes.keys.map((name) {
                        final dt = todayTimes[name]!;
                        final isHighlighted =
                            (isIn15MinWindow && name == activePrayerName) ||
                            (!isIn15MinWindow && name == nextPrayerName);

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 15,
                          ),
                          decoration: BoxDecoration(
                            color: isHighlighted
                                ? const Color(0xFF16325B)
                                      .withValues(alpha: 0.80)
                                : const Color(0xFF0F1E36)
                                      .withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isHighlighted
                                  ? Colors.amber.withValues(alpha: 0.4)
                                  : Colors.white.withValues(alpha: 0.05),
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
                                  color: isHighlighted
                                      ? Colors.amber
                                      : Colors.white,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                _formatTime12(dt),
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  color: isHighlighted
                                      ? Colors.amberAccent
                                      : Colors.white70,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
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

// ================= شاشة الإعدادات الشاملة مع مشغل الصوت =================
class SettingsScreen extends StatefulWidget {
  final AppSettingsData initialSettings;
  final ValueChanged<AppSettingsData>? onSettingsChanged;
  const SettingsScreen({
    super.key,
    required this.initialSettings,
    this.onSettingsChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late AppSettingsData settings;
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isPlayingPreview = false;
  bool _isCheckingUpdate = false;
  bool _isUpdatingLocation = false;
  bool _isClosing = false;

  final List<String> _methods = [
    'تلقائي (مستحسن - حسب الدولة والموقع)',
    'وزارة الأوقاف الأردنية (الأردن - فجر 18°، مغرب +5د، عشاء 18°)',
    'أم القرى - مكة المكرمة (السعودية ودول الخليج العربي - فجر 18.5° وعشاء 90 دقيقة)',
    'الهيئة المصرية العامة للمساحة (مصر، فلسطين، بلاد الشام - فجر 19.5° وعشاء 17.5°)',
    'تقويم دولة الكويت (الكويت - فجر 18° وعشاء 17.5°)',
    'تقويم دولة الإمارات (دبي - فجر 18.2° وعشاء 18.2°)',
    'رابطة العالم الإسلامي (الدول العربية والإسلامية - فجر 18° وعشاء 17°)',
    'جامعة العلوم الإسلامية بكراتشي (فجر 18° وعشاء 18°)',
  ];

  final List<String> _athanModes = [
    'أذان كامل',
    'تكبير فقط (الله أكبر مرتين)',
    'صامت (اهتزاز فقط)',
  ];

  final Map<String, String> _voiceFileMap = {
    'أذان الحرم المكي (الشيخ علي ملا)': 'audio/athan_makkah.mp3',
    'أذان المسجد النبوي الشريف': 'audio/athan_madinah.mp3',
    'أذان المسجد الأقصى المبارك': 'audio/athan_quds.mp3',
    'أذان مصر (الشيخ عبد الباسط)': 'audio/athan_masr.mp3',
    'أذان الفجر (الصلاة خير من النوم)': 'audio/athan_fajr.mp3',
  };

  String? _previewingPrayer;

  @override
  void initState() {
    super.initState();
    settings = AppSettingsData(
      autoLocation: widget.initialSettings.autoLocation,
      savedLat: widget.initialSettings.savedLat,
      savedLng: widget.initialSettings.savedLng,
      locationLabel: widget.initialSettings.locationLabel,
      selectedMethod: widget.initialSettings.selectedMethod,
      asrMethod: widget.initialSettings.asrMethod,
      athanMode: widget.initialSettings.athanMode,
      athanSound: widget.initialSettings.athanSound,
      vibration: widget.initialSettings.vibration,
      reminderMinutes: widget.initialSettings.reminderMinutes,
      selectedAthanVoice: widget.initialSettings.selectedAthanVoice,
      headsUpNotification: widget.initialSettings.headsUpNotification,
      stopWithVolumeButtons: widget.initialSettings.stopWithVolumeButtons,
      stopWithShake: widget.initialSettings.stopWithShake,
      adjustments: Map<String, int>.from(
        widget.initialSettings.prayerAdjustments,
      ),
      volumes: Map<String, int>.from(widget.initialSettings.prayerVolumes),
      voices: Map<String, String>.from(widget.initialSettings.prayerVoices),
      modes: Map<String, String>.from(widget.initialSettings.prayerModes),
      autoSilentEnabled: widget.initialSettings.autoSilentEnabled,
      autoSilentDuration: widget.initialSettings.autoSilentDuration,
      iqamaEnabled: widget.initialSettings.iqamaEnabled,
      iqamaMinutes: Map<String, int>.from(
        widget.initialSettings.prayerIqamaMinutes,
      ),
    );

    settings.selectedMethod = AppSettingsData.normalizeMethodName(settings.selectedMethod);
    if (!_methods.contains(settings.selectedMethod)) {
      settings.selectedMethod = _methods.first;
    }

    _audioPlayer.onPlayerComplete.listen((event) {
      if (mounted) {
        setState(() {
          _isPlayingPreview = false;
          _previewingPrayer = null;
        });
      }
    });
  }

  @override
  void dispose() {
    try {
      _audioPlayer.dispose();
    } catch (_) {}
    super.dispose();
  }

  /// دالة حفظ موحدة فورية في SharedPreferences وإشعار الشاشة الرئيسية
  Future<void> _saveSettingsNow() async {
    try {
      await settings.saveToPrefs();
    } catch (e) {
      debugPrint('Auto-save error: $e');
    }
    try {
      widget.onSettingsChanged?.call(settings);
    } catch (_) {}
  }

  /// تطبيق أي تعديل على الإعدادات مع الحفظ التلقائي الفوري
  void _updateAndSave(VoidCallback mutate) {
    if (mounted) {
      setState(mutate);
    } else {
      mutate();
    }
    unawaited(_saveSettingsNow());
  }

  void _stopPreviewSafely() {
    try {
      unawaited(_audioPlayer.stop());
    } catch (_) {}
  }

  Future<void> _refreshGpsInSettings() async {
    setState(() => _isUpdatingLocation = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('يرجى تفعيل خدمة الموقع (GPS) في إعدادات الهاتف أولاً'),
            backgroundColor: Colors.orangeAccent,
          ),
        );
        return;
      }

      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('لم يتم منح إذن الموقع الجغرافي للتطبيق'),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      final label = _PrayerTimesScreenState._resolveFriendlyLocationLabel(
        pos.latitude,
        pos.longitude,
      );
      if (mounted) {
        setState(() {
          settings.savedLat = pos.latitude;
          settings.savedLng = pos.longitude;
          settings.locationLabel = label;
        });
      } else {
        settings.savedLat = pos.latitude;
        settings.savedLng = pos.longitude;
        settings.locationLabel = label;
      }
      await _saveSettingsNow();
      messenger.showSnackBar(
        SnackBar(
          content: Text('✅ تم تحديث موقعك بدقة: $label'),
          backgroundColor: const Color(0xFF1B5E20),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('تعذر الحصول على إشارة GPS حالياً، يمكنك اختيار مدينتك يدوياً'),
          backgroundColor: Colors.orangeAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isUpdatingLocation = false);
      }
    }
  }

  Future<void> _previewPrayerAthan(String prayerName) async {
    try {
      if (_isPlayingPreview && _previewingPrayer == prayerName) {
        await _audioPlayer.stop();
        setState(() {
          _isPlayingPreview = false;
          _previewingPrayer = null;
        });
        return;
      }

      final mode = settings.prayerModes[prayerName] ?? settings.athanMode;
      if (mode == 'صامت (اهتزاز فقط)') {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('هذه الصلاة مضبوطة على وضع صامت بدون صوت'),
              backgroundColor: Colors.orangeAccent,
              duration: Duration(seconds: 2),
            ),
          );
        }
        return;
      }

      final voice = settings.prayerVoices[prayerName] ?? settings.selectedAthanVoice;
      final vol = ((settings.prayerVolumes[prayerName] ?? 100) / 100.0).clamp(0.0, 1.0);

      String assetPath = _voiceFileMap[voice] ?? 'audio/athan_makkah.mp3';
      if (mode == 'تكبير فقط (الله أكبر مرتين)') {
        assetPath = 'audio/athan_takbeer.m4a';
      }

      await _audioPlayer.stop();
      await _audioPlayer.setVolume(vol);
      await _audioPlayer.play(AssetSource(assetPath));
      setState(() {
        _isPlayingPreview = true;
        _previewingPrayer = prayerName;
      });
    } catch (e) {
      debugPrint('Error previewing prayer athan: $e');
    }
  }

  void _showDndPermissionDialog() {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF091426),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Colors.white24),
          ),
          title: const Row(
            children: [
              Icon(Icons.do_not_disturb_on_total_silence, color: Colors.orangeAccent, size: 28),
              SizedBox(width: 8),
              Text(
                'صلاحية وضع الصامت (DND)',
                style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: const Text(
            'ليتمكن التطبيق من تحويل هاتفك تلقائياً للوضع الصامت وقت الصلاة وإعادته للعام بعدها، يحتاج نظام أندرويد منك تفعيل إذن "الوصول إلى عدم الإزعاج" (Do Not Disturb).\n\nاضغط على الزر أدناه لتفعيل الإذن من إعدادات الهاتف.',
            style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('لاحقاً', style: TextStyle(color: Colors.white60)),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1B5E20),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.settings, size: 18),
              label: const Text('منح الإذن الآن'),
              onPressed: () async {
                Navigator.pop(ctx);
                await NotificationService().requestDndPermission();
                await _saveSettingsNow();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 8, right: 4),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.amberAccent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }

  void _showTestAthanDialog() {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF091426),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Colors.white24),
          ),
          title: const Row(
            children: [
              Icon(Icons.notifications_active, color: Colors.amberAccent, size: 28),
              SizedBox(width: 8),
              Text(
                'تجربة تنبيه الأذان',
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'اختر كيف تريد تجربة صوت الأذان والإشعار:',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
              const SizedBox(height: 16),
              ListTile(
                tileColor: Colors.white.withValues(alpha: 0.06),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: Colors.greenAccent, width: 1),
                ),
                leading: const Icon(Icons.play_circle_fill, color: Colors.greenAccent, size: 32),
                title: const Text(
                  '1. تجربة فورية الآن ⚡',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                ),
                subtitle: const Text(
                  'سيصدح صوت الأذان ويظهر الإشعار في نفس اللحظة',
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  final testMode = settings.prayerModes['الظهر'] ?? 'أذان كامل';
                  final testVoiceLabel = settings.prayerVoices['الظهر'] ?? settings.selectedAthanVoice;
                  final testVol = (settings.prayerVolumes['الظهر'] ?? 100) / 100.0;
                  final nativeVoice = NotificationService.resolveNativeVoiceKey(
                    prayerName: 'الظهر',
                    voiceName: testVoiceLabel,
                    athanMode: testMode,
                  );
                  await NotificationService().showInstantNotification(
                    prayerName: 'تجربة الأذان',
                    voiceName: nativeVoice,
                    athanMode: testMode,
                    vibration: settings.vibration,
                    volume: testVol,
                    stopWithVolumeButtons: settings.stopWithVolumeButtons,
                    stopWithShake: settings.stopWithShake,
                  );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('🔔 تم تشغيل الأذان عبر النظام الموحد (اكبس أي زر لإيقافه)'),
                        backgroundColor: Color(0xFF1B5E20),
                        duration: Duration(seconds: 4),
                      ),
                    );
                  }
                },
              ),
              const SizedBox(height: 12),
              ListTile(
                tileColor: Colors.white.withValues(alpha: 0.06),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: Colors.amberAccent, width: 1),
                ),
                leading: const Icon(Icons.screen_lock_portrait, color: Colors.amberAccent, size: 32),
                title: const Text(
                  '2. تجربة مع قفل الشاشة (بعد 5 ثوانٍ) 📱',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                ),
                subtitle: const Text(
                  'اضغط هنا واقفل شاشة هاتفك لاختبار الأذان في الخلفية',
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  final testMode = settings.prayerModes['الظهر'] ?? 'أذان كامل';
                  final testVoiceLabel = settings.prayerVoices['الظهر'] ?? settings.selectedAthanVoice;
                  final testVol = (settings.prayerVolumes['الظهر'] ?? 100) / 100.0;
                  final nativeVoice = NotificationService.resolveNativeVoiceKey(
                    prayerName: 'الظهر',
                    voiceName: testVoiceLabel,
                    athanMode: testMode,
                  );
                  await NotificationService().testAthanNotification(
                    delaySeconds: 5,
                    voiceName: nativeVoice,
                    athanMode: testMode,
                    vibration: settings.vibration,
                    volume: testVol,
                    stopWithVolumeButtons: settings.stopWithVolumeButtons,
                    stopWithShake: settings.stopWithShake,
                  );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('📱 اقفل شاشة هاتفك الآن فوراً! سيبدأ الأذان بعد 5 ثوانٍ'),
                        backgroundColor: Color(0xFF1B5E20),
                        duration: Duration(seconds: 4),
                      ),
                    );
                  }
                },
              ),
              const SizedBox(height: 12),
              ListTile(
                tileColor: Colors.white.withValues(alpha: 0.06),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: Colors.lightBlueAccent, width: 1),
                ),
                leading: const Icon(Icons.settings_suggest, color: Colors.lightBlueAccent, size: 32),
                title: const Text(
                  '3. إعدادات عمل الأذان والتلفون مطفأ ⚙️',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                ),
                subtitle: const Text(
                  'خطوات هامة لهواتف شاومي وسامسونج وهواوي لضمان صدور الصوت دائماً',
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _showBackgroundSettingsGuide(context);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إغلاق', style: TextStyle(color: Colors.white70)),
            ),
          ],
        ),
      ),
    );
  }

  void _showBackgroundSettingsGuide(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF091426),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Colors.white24),
          ),
          title: const Row(
            children: [
              Icon(Icons.battery_alert, color: Colors.orangeAccent, size: 28),
              SizedBox(width: 8),
              Text(
                'إعدادات عمل الأذان بدون انقطاع',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'لضمان أن يرفع الأذان في وقته تماماً حتى وشاشة هاتفك مغلقة والتطبيق مسكر نهائياً:',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 12),
                _buildGuideItem(
                  '1. إلغاء قيود البطارية (مهم جداً):',
                  'ادخل لإعدادات التطبيق واضبط استخدام البطارية على (بلا قيود - Unrestricted) حتى لا يوقف نظام أندرويد الأذان.',
                ),
                const SizedBox(height: 8),
                _buildGuideItem(
                  '2. التشغيل التلقائي (لهواتف شاومي، سامسونج، هواوي):',
                  'فعّل خيار (التشغيل التلقائي / Autostart) للتطبيق لكي يعمل في الخلفية تلقائياً.',
                ),
                const SizedBox(height: 8),
                _buildGuideItem(
                  '3. إذن المنبهات والتذكيرات (Alarms):',
                  'تأكد من السماح للتطبيق بإطلاق التنبيهات الدقيقة في الوقت المحدد.',
                ),
                const SizedBox(height: 8),
                _buildGuideItem(
                  '4. صوت الهاتف وشاشة القفل:',
                  'تأكد أن هاتفك ليس في وضع الصامت (Mute) وأن إشعارات شاشة القفل مسموحة.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إغلاق', style: TextStyle(color: Colors.white70)),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1B5E20),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.settings, size: 18),
              label: const Text('فتح إعدادات الهاتف للتطبيق'),
              onPressed: () async {
                Navigator.pop(ctx);
                await openAppSettings();
                await _saveSettingsNow();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGuideItem(String title, String desc) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.amberAccent,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            desc,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ],
      ),
    );
  }

  void _showAdjustmentInputDialog(String prayerName, int currentValue) {
    final controller = TextEditingController(text: currentValue.toString());
    bool cancelled = false;

    void applyFromText(String rawText) {
      final parsed = int.tryParse(rawText.trim());
      if (parsed != null) {
        _updateAndSave(() {
          settings.prayerAdjustments[prayerName] = parsed;
        });
      }
    }

    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF091426),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Colors.white24),
          ),
          title: Row(
            children: [
              const Icon(Icons.edit_calendar, color: Colors.amberAccent, size: 26),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'معايرة وقت صلاة $prayerName',
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'أدخل عدد الدقائق بالتقديم (+) أو التأخير (-):',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  keyboardType: const TextInputType.numberWithOptions(signed: true),
                  textAlign: TextAlign.center,
                  onChanged: applyFromText,
                  onSubmitted: (val) {
                    applyFromText(val);
                    Navigator.pop(ctx);
                  },
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.08),
                    suffixText: 'دقيقة',
                    suffixStyle: const TextStyle(color: Colors.white60, fontSize: 14),
                    hintText: 'مثال: 5 أو -3',
                    hintStyle: const TextStyle(color: Colors.white30, fontSize: 14),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Colors.white24),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Colors.greenAccent, width: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'خيارات سريعة بضغطة واحدة (تُحفظ تلقائياً):',
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [-15, -10, -5, -2, 0, 2, 5, 10, 15, 20].map((val) {
                    final label = val == 0 ? '0 (تصفير)' : val > 0 ? '+$val د' : '$val د';
                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        controller.text = val.toString();
                        _updateAndSave(() {
                          settings.prayerAdjustments[prayerName] = val;
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Text(
                          label,
                          style: const TextStyle(color: Colors.amberAccent, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                cancelled = true;
                _updateAndSave(() {
                  settings.prayerAdjustments[prayerName] = currentValue;
                });
                Navigator.pop(ctx);
              },
              child: const Text('إلغاء', style: TextStyle(color: Colors.white70)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1B5E20),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                final entered = int.tryParse(controller.text.trim()) ?? currentValue;
                _updateAndSave(() {
                  settings.prayerAdjustments[prayerName] = entered;
                });
                Navigator.pop(ctx);
              },
              child: const Text('حفظ التعديل ✅'),
            ),
          ],
        ),
      ),
    ).then((_) {
      if (!cancelled) {
        applyFromText(controller.text);
      }
      unawaited(_saveSettingsNow());
      controller.dispose();
    });
  }

  Widget _buildGlassCard({required List<Widget> children}) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF091426).withValues(alpha: 0.70),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      ),
    );
  }

  Widget _buildCustomSwitch({
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      value: value,
      onChanged: onChanged,
      activeThumbColor: Colors.white,
      activeTrackColor: Colors.white38,
      inactiveThumbColor: Colors.white54,
      inactiveTrackColor: Colors.black26,
      title: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style: const TextStyle(fontSize: 12, color: Colors.white60),
            )
          : null,
    );
  }

  Future<void> _saveAndClose() async {
    if (_isClosing) return;
    _isClosing = true;
    try {
      await _audioPlayer.stop().timeout(const Duration(milliseconds: 500));
    } catch (_) {}
    await _saveSettingsNow();
    if (mounted) {
      Navigator.of(context).pop<AppSettingsData>(settings);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<AppSettingsData>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _saveAndClose();
        }
      },
      child: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF01040A),
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(
            image: DecorationImage(
              image: const AssetImage('assets/bg.jpg'),
              fit: BoxFit.cover,
              colorFilter: ColorFilter.mode(
                Colors.black.withValues(alpha: 0.85),
                BlendMode.darken,
              ),
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.arrow_forward_ios,
                          color: Colors.white,
                          size: 20,
                        ),
                        onPressed: _saveAndClose,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'إعدادات التطبيق',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    children: [
                      // 1. الموقع وطريقة الحساب
                      _buildSectionTitle(
                        'الموقع وطريقة الحساب',
                        Icons.location_on_outlined,
                      ),
                      _buildGlassCard(
                        children: [
                          _buildCustomSwitch(
                            title: 'تحديد الموقع تلقائياً (GPS)',
                            subtitle: settings.autoLocation
                                ? 'الموقع الحالي: ${settings.locationLabel}'
                                : 'اختر مدينتك يدوياً من القائمة أدناه',
                            value: settings.autoLocation,
                            onChanged: (val) {
                              _updateAndSave(() {
                                settings.autoLocation = val;
                                if (!val &&
                                    !kPresetCities.any((c) => c.name == settings.locationLabel)) {
                                  final stripped = settings.locationLabel.replaceAll(' (GPS)', '');
                                  final matched = kPresetCities.where((c) => c.name == stripped);
                                  final targetCity = matched.isNotEmpty ? matched.first : kPresetCities.first;
                                  settings.savedLat = targetCity.lat;
                                  settings.savedLng = targetCity.lng;
                                  settings.locationLabel = targetCity.name;
                                }
                              });
                              if (val) {
                                _refreshGpsInSettings();
                              }
                            },
                          ),
                          if (settings.autoLocation) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'الإحداثيات: ${settings.savedLat.toStringAsFixed(3)}, ${settings.savedLng.toStringAsFixed(3)}',
                                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.amberAccent,
                                      side: const BorderSide(color: Colors.amberAccent, width: 1),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    ),
                                    icon: _isUpdatingLocation
                                        ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.amberAccent),
                                          )
                                        : const Icon(Icons.my_location, size: 15),
                                    label: Text(
                                      _isUpdatingLocation ? 'جارٍ التحديد...' : 'تحديث الموقع (GPS)',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    onPressed: _isUpdatingLocation ? null : _refreshGpsInSettings,
                                  ),
                                ],
                              ),
                            ),
                          ] else ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white12),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    isExpanded: true,
                                    dropdownColor: const Color(0xFF091426),
                                    value: kPresetCities.any((c) => c.name == settings.locationLabel)
                                        ? settings.locationLabel
                                        : kPresetCities.first.name,
                                    icon: const Icon(Icons.location_city, color: Colors.amberAccent, size: 18),
                                    items: [
                                      for (final city in kPresetCities)
                                        DropdownMenuItem(
                                          value: city.name,
                                          child: Text(
                                            city.name,
                                            style: const TextStyle(fontSize: 13, color: Colors.white),
                                          ),
                                        ),
                                    ],
                                    onChanged: (val) {
                                      if (val != null) {
                                        final chosen = kPresetCities.firstWhere((c) => c.name == val);
                                        _updateAndSave(() {
                                          settings.savedLat = chosen.lat;
                                          settings.savedLng = chosen.lng;
                                          settings.locationLabel = chosen.name;
                                        });
                                      }
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ],
                          const Divider(color: Colors.white10, height: 1),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.public, color: Colors.amberAccent, size: 18),
                                    SizedBox(width: 8),
                                    Text(
                                      'طريقة الحساب الفلكي المعتمدة للدول',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'اختر التقويم الفلكي المعتمد في دولتك أو اتركه تلقائياً:',
                                  style: TextStyle(color: Colors.white60, fontSize: 12),
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.06),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.white12),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      isExpanded: true,
                                      dropdownColor: const Color(0xFF091426),
                                      value: settings.selectedMethod,
                                      icon: const Icon(Icons.arrow_drop_down, color: Colors.amberAccent),
                                      items: [
                                        for (final method in _methods)
                                          DropdownMenuItem(
                                            value: method,
                                            child: Text(
                                              method,
                                              style: const TextStyle(fontSize: 12, color: Colors.white),
                                            ),
                                          ),
                                      ],
                                      onChanged: (val) {
                                        if (val != null) {
                                          _updateAndSave(() => settings.selectedMethod = val);
                                        }
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        ],
                      ),

                      // 2. نظام التنبيهات والأذان الموحد (نظام واحد فقط لجميع الصلوات دون تكرار)
                      _buildSectionTitle(
                        'التنبيهات والأذان (النظام الموحد)',
                        Icons.notifications_active_outlined,
                      ),
                      _buildGlassCard(
                        children: [
                          _buildCustomSwitch(
                            title: 'تفعيل تنبيهات الصلاة والأذان',
                            subtitle: 'تشغيل نظام الأذان الموحد عند دخول وقت الصلاة',
                            value: settings.athanSound,
                            onChanged: (val) =>
                                _updateAndSave(() => settings.athanSound = val),
                          ),
                          const Divider(color: Colors.white10, height: 1),
                          _buildCustomSwitch(
                            title: 'الاهتزاز مع الأذان',
                            subtitle: 'اهتزاز الجهاز عند دخول وقت الصلاة',
                            value: settings.vibration,
                            onChanged: (val) =>
                                _updateAndSave(() => settings.vibration = val),
                          ),
                          const Divider(color: Colors.white10, height: 1),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'التذكير قبل الأذان',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                        ),
                                      ),
                                      SizedBox(height: 2),
                                      Text(
                                        'تنبيه مسبق للاستعداد للصلاة (0 للإيقاف، حتى 20 دقيقة)',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.white60,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.white12),
                                  ),
                                  child: Row(
                                    children: [
                                      IconButton(
                                        icon: const Icon(
                                          Icons.remove,
                                          size: 18,
                                          color: Colors.white,
                                        ),
                                        onPressed: () {
                                          if (settings.reminderMinutes > 0) {
                                            _updateAndSave(
                                              () => settings.reminderMinutes--,
                                            );
                                          }
                                        },
                                      ),
                                      Text(
                                        settings.reminderMinutes == 0
                                            ? 'إيقاف'
                                            : '${settings.reminderMinutes} د',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                          color: Colors.white,
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.add,
                                          size: 18,
                                          color: Colors.white,
                                        ),
                                        onPressed: () {
                                          if (settings.reminderMinutes < 20) {
                                            _updateAndSave(
                                              () => settings.reminderMinutes++,
                                            );
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (settings.athanSound) ...[
                            const Divider(color: Colors.white10, height: 1),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'إعدادات الأذان لكل صلاة (تطبيق سريع للكل أو تخصيص منفرد):',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      for (final quickMode in _athanModes)
                                        ActionChip(
                                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                                          side: const BorderSide(color: Colors.white24),
                                          label: Text(
                                            'الكل: ${quickMode == 'أذان كامل' ? 'أذان كامل' : quickMode.startsWith('تكبير') ? 'تكبير فقط' : 'صامت'}',
                                            style: const TextStyle(color: Colors.amberAccent, fontSize: 11, fontWeight: FontWeight.bold),
                                          ),
                                          onPressed: () {
                                            _stopPreviewSafely();
                                            _updateAndSave(() {
                                              settings.athanMode = quickMode;
                                              for (final p in ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء']) {
                                                settings.prayerModes[p] = quickMode;
                                              }
                                              _isPlayingPreview = false;
                                              _previewingPrayer = null;
                                            });
                                          },
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            for (final pName in ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء']) ...[
                              const Divider(color: Colors.white10, height: 1),
                              Theme(
                                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                                child: ExpansionTile(
                                  iconColor: Colors.amberAccent,
                                  collapsedIconColor: Colors.white70,
                                  leading: buildPrayerAtmosphereBadge(pName, size: 34),
                                  title: Text(
                                    'أذان صلاة $pName',
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                                  ),
                                  subtitle: Text(
                                    '${settings.prayerModes[pName] ?? settings.athanMode} • الصوت: ${settings.prayerVolumes[pName] ?? 100}%',
                                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                                  ),
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              const Text(
                                                'نوع الأذان:',
                                                style: TextStyle(color: Colors.white, fontSize: 13),
                                              ),
                                              DropdownButtonHideUnderline(
                                                child: DropdownButton<String>(
                                                  dropdownColor: const Color(0xFF091426),
                                                  icon: const Icon(Icons.arrow_drop_down, color: Colors.white),
                                                  value: settings.prayerModes[pName] ?? settings.athanMode,
                                                  items: [
                                                    for (final mode in _athanModes)
                                                      DropdownMenuItem(
                                                        value: mode,
                                                        child: Text(mode, style: const TextStyle(fontSize: 12, color: Colors.white)),
                                                      ),
                                                  ],
                                                  onChanged: (val) {
                                                    if (val != null) {
                                                      _stopPreviewSafely();
                                                      _updateAndSave(() {
                                                        settings.prayerModes[pName] = val;
                                                        _isPlayingPreview = false;
                                                        _previewingPrayer = null;
                                                      });
                                                    }
                                                  },
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          if ((settings.prayerModes[pName] ?? settings.athanMode) != 'صامت (اهتزاز فقط)' &&
                                              (settings.prayerModes[pName] ?? settings.athanMode) != 'تكبير فقط (الله أكبر مرتين)') ...[
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                const Text(
                                                  'صوت المؤذن:',
                                                  style: TextStyle(color: Colors.white, fontSize: 13),
                                                ),
                                                DropdownButtonHideUnderline(
                                                  child: DropdownButton<String>(
                                                    dropdownColor: const Color(0xFF091426),
                                                    icon: const Icon(Icons.arrow_drop_down, color: Colors.white),
                                                    value: settings.prayerVoices[pName] ?? settings.selectedAthanVoice,
                                                    items: [
                                                      for (final voice in _voiceFileMap.keys)
                                                        DropdownMenuItem(
                                                          value: voice,
                                                          child: SizedBox(
                                                            width: 170,
                                                            child: Text(
                                                              voice,
                                                              style: const TextStyle(fontSize: 12, color: Colors.white),
                                                              overflow: TextOverflow.ellipsis,
                                                            ),
                                                          ),
                                                        ),
                                                    ],
                                                    onChanged: (val) {
                                                      if (val != null) {
                                                        _stopPreviewSafely();
                                                        _updateAndSave(() {
                                                          settings.prayerVoices[pName] = val;
                                                          if (pName != 'الفجر') {
                                                            settings.selectedAthanVoice = val;
                                                          }
                                                          _isPlayingPreview = false;
                                                          _previewingPrayer = null;
                                                        });
                                                      }
                                                    },
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                          ],
                                          if ((settings.prayerModes[pName] ?? settings.athanMode) != 'صامت (اهتزاز فقط)') ...[
                                            Row(
                                              children: [
                                                const Text(
                                                  'مستوى الصوت:',
                                                  style: TextStyle(color: Colors.white, fontSize: 13),
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  '${settings.prayerVolumes[pName] ?? 100}%',
                                                  style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold, fontSize: 13),
                                                ),
                                                Expanded(
                                                  child: Slider(
                                                    value: (settings.prayerVolumes[pName] ?? 100).toDouble(),
                                                    min: 10,
                                                    max: 100,
                                                    divisions: 18,
                                                    activeColor: Colors.amberAccent,
                                                    inactiveColor: Colors.white24,
                                                    onChanged: (val) {
                                                      _updateAndSave(() {
                                                        settings.prayerVolumes[pName] = val.round();
                                                      });
                                                    },
                                                    onChangeEnd: (_) {
                                                      unawaited(_saveSettingsNow());
                                                    },
                                                  ),
                                                ),
                                              ],
                                            ),
                                            Align(
                                              alignment: Alignment.centerLeft,
                                              child: TextButton.icon(
                                                style: TextButton.styleFrom(
                                                  foregroundColor: Colors.greenAccent,
                                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                                ),
                                                icon: Icon(
                                                  _isPlayingPreview && _previewingPrayer == pName
                                                      ? Icons.stop_circle
                                                      : Icons.play_circle_fill,
                                                  size: 20,
                                                ),
                                                label: Text(
                                                  _isPlayingPreview && _previewingPrayer == pName
                                                      ? 'إيقاف المعاينة'
                                                      : 'معاينة صوت أذان $pName',
                                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                                ),
                                                onPressed: () => _previewPrayerAthan(pName),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),

                      // 2.2 نظام الوضع الصامت التلقائي
                      _buildSectionTitle(
                        'نظام الوضع الصامت التلقائي (DND)',
                        Icons.do_not_disturb_on_total_silence,
                      ),
                      _buildGlassCard(
                        children: [
                          _buildCustomSwitch(
                            title: 'تحويل الهاتف للصامت وقت الصلاة تلقائياً',
                            subtitle: 'كتم صوت رنين الهاتف والتنبيهات أثناء الصلاة لمنع التشويش',
                            value: settings.autoSilentEnabled,
                            onChanged: (val) async {
                              if (val) {
                                final hasPerm = await NotificationService().checkDndPermission();
                                if (!hasPerm && mounted) {
                                  _showDndPermissionDialog();
                                }
                              }
                              _updateAndSave(() => settings.autoSilentEnabled = val);
                            },
                          ),
                          if (settings.autoSilentEnabled) ...[
                            const Divider(color: Colors.white10, height: 1),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'مدة البقاء في الوضع الصامت بعد الأذان:',
                                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: Colors.white12),
                                    ),
                                    child: DropdownButtonHideUnderline(
                                      child: DropdownButton<int>(
                                        dropdownColor: const Color(0xFF091426),
                                        icon: const Icon(Icons.arrow_drop_down, color: Colors.amberAccent),
                                        isExpanded: true,
                                        value: settings.autoSilentDuration,
                                        items: const [
                                          DropdownMenuItem(value: 15, child: Text('لمدة 15 دقيقة ثم العودة للعام تلقائياً', style: TextStyle(color: Colors.white, fontSize: 13))),
                                          DropdownMenuItem(value: 20, child: Text('لمدة 20 دقيقة (مستحسن) ثم العودة للعام', style: TextStyle(color: Colors.white, fontSize: 13))),
                                          DropdownMenuItem(value: 30, child: Text('لمدة 30 دقيقة ثم العودة للعام تلقائياً', style: TextStyle(color: Colors.white, fontSize: 13))),
                                          DropdownMenuItem(value: 45, child: Text('لمدة 45 دقيقة ثم العودة للعام تلقائياً', style: TextStyle(color: Colors.white, fontSize: 13))),
                                          DropdownMenuItem(value: 0, child: Text('إبقاء الصامت حتى تقوم بإرجاعه يدوياً', style: TextStyle(color: Colors.amberAccent, fontSize: 13, fontWeight: FontWeight.bold))),
                                        ],
                                        onChanged: (val) {
                                          if (val != null) {
                                            _updateAndSave(() => settings.autoSilentDuration = val);
                                          }
                                        },
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: Colors.amberAccent,
                                            side: const BorderSide(color: Colors.amberAccent, width: 1),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                            padding: const EdgeInsets.symmetric(vertical: 8),
                                          ),
                                          icon: const Icon(Icons.security, size: 16),
                                          label: const Text('فحص إذن الصامت', style: TextStyle(fontSize: 12)),
                                          onPressed: () async {
                                            final messenger = ScaffoldMessenger.of(context);
                                            final granted = await NotificationService().checkDndPermission();
                                            if (!granted) {
                                              if (mounted) _showDndPermissionDialog();
                                            } else {
                                              messenger.showSnackBar(
                                                const SnackBar(
                                                  content: Text('✅ صلاحية الوصول لعدم الإزعاج مفعّلة وجاهزة!'),
                                                  backgroundColor: Color(0xFF1B5E20),
                                                ),
                                              );
                                            }
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.white.withValues(alpha: 0.1),
                                            foregroundColor: Colors.white,
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                            padding: const EdgeInsets.symmetric(vertical: 8),
                                          ),
                                          icon: const Icon(Icons.volume_up, size: 16),
                                          label: const Text('إرجاع للعام الآن', style: TextStyle(fontSize: 12)),
                                          onPressed: () async {
                                            final messenger = ScaffoldMessenger.of(context);
                                            await NotificationService().restoreRingerMode();
                                            messenger.showSnackBar(
                                              const SnackBar(
                                                content: Text('🔔 تم إرجاع الهاتف إلى وضع الرنين العام'),
                                                backgroundColor: Color(0xFF1B5E20),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),

                      // 2.3 مؤقت وتنبيه الإقامة
                      _buildSectionTitle(
                        'مؤقت وتنبيه الإقامة (Iqama Timer)',
                        Icons.timer_outlined,
                      ),
                      _buildGlassCard(
                        children: [
                          _buildCustomSwitch(
                            title: 'تفعيل مؤقت وتنبيه وقت الإقامة',
                            subtitle: 'بدء مؤقت بعد الأذان وتنبيهك عند حان موعد إقامة الصلاة',
                            value: settings.iqamaEnabled,
                            onChanged: (val) => _updateAndSave(() => settings.iqamaEnabled = val),
                          ),
                          if (settings.iqamaEnabled) ...[
                            const Divider(color: Colors.white10, height: 1),
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.info_outline, color: Colors.amberAccent, size: 20),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'حدد وقت الإقامة لكل صلاة (1 إلى 30 دقيقة). عند انتهاء المؤقت سيصدر التطبيق تنبيهاً خفيفاً وإشعاراً بإقامة الصلاة.',
                                        style: TextStyle(color: Colors.white70, fontSize: 11, height: 1.4),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            for (final pName in ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء']) ...[
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'إقامة صلاة $pName:',
                                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                                    ),
                                    Container(
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.08),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: Colors.white12),
                                      ),
                                      child: Row(
                                        children: [
                                          IconButton(
                                            icon: const Icon(Icons.remove, size: 18, color: Colors.white),
                                            onPressed: () {
                                              final cur = settings.prayerIqamaMinutes[pName] ?? 20;
                                              if (cur > 1) {
                                                _updateAndSave(() {
                                                  settings.prayerIqamaMinutes[pName] = cur - 1;
                                                });
                                              }
                                            },
                                          ),
                                          Text(
                                            '${settings.prayerIqamaMinutes[pName] ?? 20} دقيقة',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                              color: Colors.amberAccent,
                                            ),
                                          ),
                                          IconButton(
                                            icon: const Icon(Icons.add, size: 18, color: Colors.white),
                                            onPressed: () {
                                              final cur = settings.prayerIqamaMinutes[pName] ?? 20;
                                              if (cur < 30) {
                                                _updateAndSave(() {
                                                  settings.prayerIqamaMinutes[pName] = cur + 1;
                                                });
                                              }
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (pName != 'العشاء') const Divider(color: Colors.white10, height: 1),
                            ],
                          ],
                        ],
                      ),

                      // 3. خيارات الاستخدام
                      _buildSectionTitle('خيارات الاستخدام واختبار التنبيه', Icons.tune),

                      // زر كبير وواضح جداً ومميز لتجربة الأذان
                      Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1B5E20),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: const BorderSide(color: Colors.greenAccent, width: 1.5),
                            ),
                            elevation: 6,
                          ),
                          icon: const Icon(Icons.notifications_active, color: Colors.amberAccent, size: 28),
                          label: const Text(
                            'اضغط هنا لتجربة صوت الأذان والإشعار 🔔',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          onPressed: () => _showTestAthanDialog(),
                        ),
                      ),

                      _buildGlassCard(
                        children: [
                          _buildCustomSwitch(
                            title: 'إشعار علوي منبثق (Heads-up)',
                            value: settings.headsUpNotification,
                            onChanged: (val) => _updateAndSave(
                              () => settings.headsUpNotification = val,
                            ),
                          ),
                          const Divider(color: Colors.white10, height: 1),
                          _buildCustomSwitch(
                            title: 'إيقاف الأذان بأزرار الصوت',
                            subtitle: 'الضغط على زر رفع أو خفض الصوت يوقف الأذان فوراً',
                            value: settings.stopWithVolumeButtons,
                            onChanged: (val) => _updateAndSave(
                              () => settings.stopWithVolumeButtons = val,
                            ),
                          ),
                          const Divider(color: Colors.white10, height: 1),
                          _buildCustomSwitch(
                            title: 'إيقاف الأذان بهز الهاتف',
                            subtitle: 'هز الهاتف برفق لكتم وإيقاف صوت الأذان',
                            value: settings.stopWithShake,
                            onChanged: (val) =>
                                _updateAndSave(() => settings.stopWithShake = val),
                          ),
                        ],
                      ),

                      // 4. معايرة أوقات الصلوات (بالدقائق)
                      _buildSectionTitle(
                        'معايرة أوقات الصلوات (بالدقائق)',
                        Icons.more_time,
                      ),
                      _buildGlassCard(
                        children: [
                          for (final entry
                              in settings.prayerAdjustments.entries) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  // اسم الصلاة
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      entry.key,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  // زر إدخال الرقم يدوياً ومباشرة
                                  Expanded(
                                    flex: 4,
                                    child: InkWell(
                                      onTap: () => _showAdjustmentInputDialog(entry.key, entry.value),
                                      borderRadius: BorderRadius.circular(10),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.08),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.4)),
                                        ),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            const Icon(Icons.edit, size: 14, color: Colors.amberAccent),
                                            const SizedBox(width: 4),
                                            Flexible(
                                              child: Text(
                                                entry.value == 0
                                                    ? '0 دقيقة'
                                                    : entry.value > 0
                                                    ? '+${entry.value} د'
                                                    : '${entry.value} د',
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.white,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  // زري + و - للتقديم والتأخير السريع
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                        icon: const Icon(Icons.remove_circle_outline, color: Colors.white70, size: 22),
                                        onPressed: () {
                                          _updateAndSave(() {
                                            settings.prayerAdjustments[entry.key] = entry.value - 1;
                                          });
                                        },
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                        icon: const Icon(Icons.add_circle_outline, color: Colors.greenAccent, size: 22),
                                        onPressed: () {
                                          _updateAndSave(() {
                                            settings.prayerAdjustments[entry.key] = entry.value + 1;
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (entry.key !=
                                settings.prayerAdjustments.keys.last)
                              const Divider(color: Colors.white10, height: 1),
                          ],
                        ],
                      ),

                      // 5. بطاقة فحص التحديثات من GitHub
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(top: 24),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.teal.withValues(alpha: 0.15),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.system_update_alt,
                                    color: Colors.tealAccent,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'تحديثات التطبيق (GitHub)',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'الإصدار المثبت: v$currentAppVersion',
                                        style: const TextStyle(
                                          color: Colors.white54,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF00695C),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  elevation: 2,
                                ),
                                icon: _isCheckingUpdate
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.sync, size: 20),
                                label: Text(
                                  _isCheckingUpdate
                                      ? 'جارٍ فحص التحديثات...'
                                      : 'التحقق من وجود تحديث جديد',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                onPressed: _isCheckingUpdate
                                    ? null
                                    : () async {
                                        setState(() => _isCheckingUpdate = true);
                                        await checkAppUpdate(
                                          isManual: true,
                                          context: context,
                                        );
                                        if (mounted) {
                                          setState(() => _isCheckingUpdate = false);
                                        }
                                      },
                              ),
                            ),
                          ],
                        ),
                      ),

                      // 5. بطاقة الصدقة الجارية والتذكير
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(top: 24, bottom: 25),
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: const Column(
                          children: [
                            Icon(
                              Icons.auto_awesome,
                              color: Colors.amberAccent,
                              size: 24,
                            ),
                            SizedBox(height: 8),
                            Text(
                              'تذكير للمسلمين',
                              style: TextStyle(
                                color: Colors.amber,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'هذا التطبيق صدقة جارية عني وعن أمواتي وأموات المسلمين جميعاً.. نسألكم صالح الدعاء',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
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
