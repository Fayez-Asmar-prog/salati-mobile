import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// قائمة المدن العربية الجاهزة للاختيار اليدوي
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

const List<String> kCalculationMethods = [
  'تلقائي (مستحسن - حسب الدولة والموقع)',
  'وزارة الأوقاف الأردنية (الأردن - فجر 18°، مغرب +5د، عشاء 18°)',
  'أم القرى - مكة المكرمة (السعودية ودول الخليج العربي - فجر 18.5° وعشاء 90 دقيقة)',
  'الهيئة المصرية العامة للمساحة (مصر، فلسطين، بلاد الشام - فجر 19.5° وعشاء 17.5°)',
  'تقويم دولة الكويت (الكويت - فجر 18° وعشاء 17.5°)',
  'تقويم دولة الإمارات (دبي - فجر 18.2° وعشاء 18.2°)',
  'رابطة العالم الإسلامي (الدول العربية والإسلامية - فجر 18° وعشاء 17°)',
  'جامعة العلوم الإسلامية بكراتشي (فجر 18° وعشاء 18°)',
];

const List<String> kAthanModes = [
  'أذان كامل',
  'تكبير فقط (الله أكبر مرتين)',
  'صامت (اهتزاز فقط)',
];

/// خريطة أصوات المؤذنين المرتبطة مباشرة بملفات res/raw
const Map<String, String> kVoiceRawMap = {
  'أذان الحرم المكي (الشيخ علي ملا)': 'athan_makkah',
  'أذان المسجد النبوي الشريف': 'athan_madinah',
  'أذان المسجد الأقصى المبارك': 'athan_quds',
  'أذان مصر (الشيخ عبد الباسط)': 'athan_masr',
  'أذان الفجر (الصلاة خير من النوم)': 'athan_fajr',
};

/// نموذج بيانات الإعدادات الشاملة مع الحفظ الدائم في SharedPreferences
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

  // إعدادات الميزات الجديدة
  int hijriAdjustment; // -2 إلى +2 يوم حسب رؤية الهلال
  bool ongoingCountdownEnabled; // إشعار ثابت بالعدّ التنازلي للصلاة القادمة
  bool morningAdhkarReminderEnabled; // تذكير أذكار الصباح (بعد الفجر بـ 20 دقيقة)
  bool eveningAdhkarReminderEnabled; // تذكير أذكار المساء (بعد العصر بـ 20 دقيقة)
  bool sunnahFastingReminderEnabled; // تذكير صيام الاثنين والخميس
  bool whiteDaysReminderEnabled; // تذكير صيام الأيام البيض 13-14-15 هجري
  bool showDailyPrayerLog; // إظهار سجل الصلوات اليومي
  bool periodicDhikrEnabled; // تذكير دوري بالذكر والاستغفار
  int periodicDhikrIntervalHours; // الفترة بالساعات (1، 2، 3، 4)
  bool periodicDhikrNightQuietEnabled; // عدم الإزعاج ليلاً (11 م - 7 ص)
  bool fridayResponseHourReminderEnabled; // تذكير ساعة الاستجابة يوم الجمعة (قبل المغرب بساعة)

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
    this.hijriAdjustment = 0,
    this.ongoingCountdownEnabled = true,
    this.morningAdhkarReminderEnabled = true,
    this.eveningAdhkarReminderEnabled = true,
    this.sunnahFastingReminderEnabled = false,
    this.whiteDaysReminderEnabled = false,
    this.showDailyPrayerLog = true,
    this.periodicDhikrEnabled = true,
    this.periodicDhikrIntervalHours = 2,
    this.periodicDhikrNightQuietEnabled = true,
    this.fridayResponseHourReminderEnabled = true,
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

  static String cleanLocationLabel(String? raw) {
    final label = (raw ?? '').replaceAll('(GPS)', '(تلقائي)').trim();
    return label.isEmpty ? 'عمّان، الأردن' : label;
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
    'hijriAdjustment': hijriAdjustment,
    'ongoingCountdownEnabled': ongoingCountdownEnabled,
    'morningAdhkarReminderEnabled': morningAdhkarReminderEnabled,
    'eveningAdhkarReminderEnabled': eveningAdhkarReminderEnabled,
    'sunnahFastingReminderEnabled': sunnahFastingReminderEnabled,
    'whiteDaysReminderEnabled': whiteDaysReminderEnabled,
    'showDailyPrayerLog': showDailyPrayerLog,
    'periodicDhikrEnabled': periodicDhikrEnabled,
    'periodicDhikrIntervalHours': periodicDhikrIntervalHours,
    'periodicDhikrNightQuietEnabled': periodicDhikrNightQuietEnabled,
    'fridayResponseHourReminderEnabled': fridayResponseHourReminderEnabled,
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

    final rawHijriAdj = (json['hijriAdjustment'] as num?)?.toInt() ?? 0;
    final rawPeriodicHours =
        (json['periodicDhikrIntervalHours'] as num?)?.toInt() ?? 2;

    return AppSettingsData(
      autoLocation: json['autoLocation'] ?? true,
      savedLat: (json['savedLat'] as num?)?.toDouble() ?? 31.9539,
      savedLng: (json['savedLng'] as num?)?.toDouble() ?? 35.9106,
      locationLabel: cleanLocationLabel(json['locationLabel'] as String?),
      selectedMethod: normalizeMethodName(json['selectedMethod'] as String?),
      asrMethod:
          json['asrMethod'] ??
          'شافعي، مالكي، حنبلي (المعتمد في كافة الدول العربية)',
      athanMode: json['athanMode'] ?? 'أذان كامل',
      athanSound: json['athanSound'] ?? true,
      vibration: json['vibration'] ?? true,
      reminderMinutes: json['reminderMinutes'] ?? 10,
      selectedAthanVoice:
          json['selectedAthanVoice'] ?? 'أذان الحرم المكي (الشيخ علي ملا)',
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
      hijriAdjustment: rawHijriAdj.clamp(-2, 2),
      ongoingCountdownEnabled: json['ongoingCountdownEnabled'] ?? true,
      morningAdhkarReminderEnabled:
          json['morningAdhkarReminderEnabled'] ?? true,
      eveningAdhkarReminderEnabled:
          json['eveningAdhkarReminderEnabled'] ?? true,
      sunnahFastingReminderEnabled:
          json['sunnahFastingReminderEnabled'] ?? false,
      whiteDaysReminderEnabled: json['whiteDaysReminderEnabled'] ?? false,
      showDailyPrayerLog: json['showDailyPrayerLog'] ?? true,
      periodicDhikrEnabled: json['periodicDhikrEnabled'] ?? true,
      periodicDhikrIntervalHours: rawPeriodicHours.clamp(1, 4),
      periodicDhikrNightQuietEnabled:
          json['periodicDhikrNightQuietEnabled'] ?? true,
      fridayResponseHourReminderEnabled:
          json['fridayResponseHourReminderEnabled'] ?? true,
    );
  }

  AppSettingsData clone() => AppSettingsData.fromJson(toJson());

  Future<void> saveToPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('salati_saved_settings', jsonEncode(toJson()));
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
        return AppSettingsData.fromJson(map);
      }
    } catch (e) {
      debugPrint('Error loading settings from prefs: $e');
    }
    return AppSettingsData();
  }
}
