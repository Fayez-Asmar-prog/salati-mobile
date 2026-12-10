import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'update_service.dart';

/// تنسيق الوقت بنظام 12 ساعة باللغة العربية الصافية (ص / م)
String formatArabicTime12(DateTime dt) {
  final h = dt.hour;
  final m = dt.minute;
  final period = h >= 12 ? 'م' : 'ص';
  int h12 = h % 12;
  if (h12 == 0) h12 = 12;
  return '${h12.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')} $period';
}

String formatCountdownDuration(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final safe = d.isNegative ? Duration.zero : d;
  final hours = safe.inHours;
  final minutes = safe.inMinutes.remainder(60);
  final seconds = safe.inSeconds.remainder(60);
  return '${two(hours)}:${two(minutes)}:${two(seconds)}';
}

/// مواقيت السنن وأوقات الفضائل المحسوبة تلقائياً من مواقيت اليوم والغد الفعلية
class SunnahTimes {
  final DateTime duhaStart;
  final DateTime duhaEnd;
  final DateTime lastThirdNightStart;
  final DateTime fridayHourStart;
  final DateTime fridayHourEnd;
  final bool isFriday;

  const SunnahTimes({
    required this.duhaStart,
    required this.duhaEnd,
    required this.lastThirdNightStart,
    required this.fridayHourStart,
    required this.fridayHourEnd,
    required this.isFriday,
  });

  String get duhaRangeFormatted =>
      '${formatArabicTime12(duhaStart)} – ${formatArabicTime12(duhaEnd)}';

  String get lastThirdNightFormatted => formatArabicTime12(lastThirdNightStart);

  String get fridayHourRangeFormatted =>
      '${formatArabicTime12(fridayHourStart)} – ${formatArabicTime12(fridayHourEnd)}';
}

/// حاسبة المواقيت الفلكية الدقيقة (حساب تكراري على مرحلتين لمطابقة التقاويم الرسمية)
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
    // 1. الأردن: وزارة الأوقاف الأردنية (فجر 18°، مغرب +5د، عشاء 18°)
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
      return 23;
    } else if (effectiveMethod.contains('كراتشي')) {
      return 1;
    } else if (effectiveMethod.contains('أم القرى')) {
      return 4;
    } else if (effectiveMethod.contains('المصرية')) {
      return 5;
    } else if (effectiveMethod.contains('الكويت')) {
      return 9;
    } else if (effectiveMethod.contains('الإمارات') ||
        effectiveMethod.contains('دبي')) {
      return 16;
    } else if (effectiveMethod.contains('العالم الإسلامي')) {
      return 3;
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

  /// حساب وقت صلاة الضحى، بداية الثلث الأخير من الليل، وساعة الاستجابة يوم الجمعة بدقة شرعية
  static SunnahTimes calculateSunnahTimes({
    required DateTime date,
    required Map<String, DateTime> todayTimes,
    required DateTime tomorrowFajr,
  }) {
    final sunrise = todayTimes['الشروق']!;
    final dhuhr = todayTimes['الظهر']!;
    final maghrib = todayTimes['المغرب']!;

    final duhaStart = sunrise.add(const Duration(minutes: 15));
    final duhaEnd = dhuhr.subtract(const Duration(minutes: 10));

    final effectiveNextFajr = tomorrowFajr.isAfter(maghrib)
        ? tomorrowFajr
        : tomorrowFajr.add(const Duration(days: 1));
    final nightDurationSeconds =
        effectiveNextFajr.difference(maghrib).inSeconds;
    final lastThirdOffsetSeconds = (nightDurationSeconds * 2 / 3).round();
    final lastThirdNightStart =
        maghrib.add(Duration(seconds: lastThirdOffsetSeconds));

    final fridayHourStart = maghrib.subtract(const Duration(hours: 1));
    final fridayHourEnd = maghrib;

    return SunnahTimes(
      duhaStart: duhaStart,
      duhaEnd: duhaEnd,
      lastThirdNightStart: lastThirdNightStart,
      fridayHourStart: fridayHourStart,
      fridayHourEnd: fridayHourEnd,
      isFriday: date.weekday == DateTime.friday,
    );
  }
}

class AladhanCalendarService {
  AladhanCalendarService._();
  static final AladhanCalendarService instance = AladhanCalendarService._();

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
