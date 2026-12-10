/// نتيجة تحويل التاريخ الهجري والميلادي مع دعم تعديل رؤية الهلال (-2 إلى +2 يوم)
class HijriDateInfo {
  final int day;
  final int month; // 1..12
  final int year;
  final String monthName;
  final String dayName;
  final String hijriFormatted;
  final String gregorianFormatted;

  const HijriDateInfo({
    required this.day,
    required this.month,
    required this.year,
    required this.monthName,
    required this.dayName,
    required this.hijriFormatted,
    required this.gregorianFormatted,
  });
}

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

  static HijriDateInfo getHijriDate(DateTime date, {int dayAdjustment = 0}) {
    final dayName = dayNames[date.weekday - 1];

    // تحويل فلكي دقيق مع دعم تعديل الهلال (-2 إلى +2 يوم)
    final adjDate = date.add(Duration(days: 1 + dayAdjustment));
    int d = adjDate.day;
    int m = adjDate.month;
    int y = adjDate.year;

    if (m < 3) {
      y -= 1;
      m += 12;
    }

    final a = (y / 100).floorToDouble();
    final b = 2 - a + (a / 4).floorToDouble();
    final jd =
        (365.25 * (y + 4716)).floorToDouble() +
        (30.6001 * (m + 1)).floorToDouble() +
        d +
        b -
        1524.5;

    final daysSinceEpoch = jd - 1948439.5;
    final cycle = (daysSinceEpoch / 10631).floor();
    int cDays = (daysSinceEpoch - cycle * 10631).floor();

    const List<int> yearLengths = [
      354, 355, 354, 354, 355, 354, 355, 354, 354, 355,
      354, 354, 355, 354, 354, 355, 354, 355, 354, 354,
      355, 354, 354, 355, 354, 355, 354, 354, 355, 354,
    ];

    int yInCycle = 0;
    while (yInCycle < 30 && cDays >= yearLengths[yInCycle]) {
      cDays -= yearLengths[yInCycle];
      yInCycle++;
    }

    final hYear = cycle * 30 + yInCycle + 1;
    final isLeap = (yearLengths[yInCycle] == 355);

    final List<int> monthLengths = [
      30, 29, 30, 29, 30, 29, 30, 29, 30, 29, 30,
      isLeap ? 30 : 29,
    ];

    int hMonthIdx = 0;
    while (hMonthIdx < 12 && cDays >= monthLengths[hMonthIdx]) {
      cDays -= monthLengths[hMonthIdx];
      hMonthIdx++;
    }

    final hDay = cDays + 1;
    final monthName = hijriMonths[hMonthIdx];

    return HijriDateInfo(
      day: hDay,
      month: hMonthIdx + 1,
      year: hYear,
      monthName: monthName,
      dayName: dayName,
      hijriFormatted: '$hDay $monthName $hYear هـ',
      gregorianFormatted:
          '${date.day} ${gregorianMonths[date.month - 1]} ${date.year} م',
    );
  }

  static Map<String, String> getFormattedDates(
    DateTime date, {
    int dayAdjustment = 0,
  }) {
    final info = getHijriDate(date, dayAdjustment: dayAdjustment);
    return {
      'dayName': info.dayName,
      'hijri': info.hijriFormatted,
      'gregorian': info.gregorianFormatted,
    };
  }
}
