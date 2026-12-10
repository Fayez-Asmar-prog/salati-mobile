import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class PrayerLogSummary {
  final Map<String, bool> todayStatus;
  final int weeklyCompleted;
  final int weeklyTotal;

  const PrayerLogSummary({
    required this.todayStatus,
    required this.weeklyCompleted,
    this.weeklyTotal = 35,
  });
}

/// خدمة محلية 100% لسجل الصلوات اليومي والأسبوعي (تُحفظ على الجهاز فقط بخصوصية تامة)
class PrayerLogService {
  static const String _storageKey = 'salati_daily_prayer_log_v1';
  static const List<String> prayerNames = [
    'الفجر',
    'الظهر',
    'العصر',
    'المغرب',
    'العشاء',
  ];

  static String _dayKey(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static Future<Map<String, Map<String, bool>>> _loadRawMap() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final result = <String, Map<String, bool>>{};
      decoded.forEach((day, val) {
        if (val is Map) {
          result[day] = val.map((k, v) => MapEntry(k.toString(), v == true));
        }
      });
      return result;
    } catch (_) {
      return {};
    }
  }

  static Future<void> _saveRawMap(Map<String, Map<String, bool>> map) async {
    try {
      // الاحتفاظ بآخر 35 يوماً فقط لتفادي تضخم التخزين المحلي
      final cutoff = DateTime.now().subtract(const Duration(days: 35));
      final cutoffKey = _dayKey(cutoff);
      final pruned = <String, Map<String, bool>>{};
      map.forEach((k, v) {
        if (k.compareTo(cutoffKey) >= 0) {
          pruned[k] = v;
        }
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(pruned));
    } catch (_) {}
  }

  static Future<PrayerLogSummary> loadSummary(DateTime now) async {
    final all = await _loadRawMap();
    final todayKey = _dayKey(now);
    final savedToday = all[todayKey] ?? {};

    final todayStatus = <String, bool>{
      for (final p in prayerNames) p: savedToday[p] == true,
    };

    int weeklyCount = 0;
    for (int i = 0; i < 7; i++) {
      final d = now.subtract(Duration(days: i));
      final entry = all[_dayKey(d)];
      if (entry != null) {
        for (final p in prayerNames) {
          if (entry[p] == true) weeklyCount++;
        }
      }
    }

    return PrayerLogSummary(
      todayStatus: todayStatus,
      weeklyCompleted: weeklyCount,
      weeklyTotal: 35,
    );
  }

  static Future<PrayerLogSummary> togglePrayer(
    DateTime now,
    String prayerName,
  ) async {
    final all = await _loadRawMap();
    final todayKey = _dayKey(now);
    final dayMap = Map<String, bool>.from(all[todayKey] ?? {});
    dayMap[prayerName] = !(dayMap[prayerName] == true);
    all[todayKey] = dayMap;
    await _saveRawMap(all);
    return loadSummary(now);
  }
}
