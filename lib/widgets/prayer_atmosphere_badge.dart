import 'package:flutter/material.dart';

/// أيقونات أوقات الصلاة بتصميم فلكي متدرج يعكس طابع كل وقت
Widget buildPrayerAtmosphereBadge(
  String prayerName, {
  bool isHighlighted = false,
  double size = 40,
}) {
  List<Color> gradientColors;
  Color iconColor;
  Color borderColor;
  Color glowColor;
  IconData iconData;

  switch (prayerName) {
    case 'الفجر':
      gradientColors = [
        const Color(0xFF0A192F),
        const Color(0xFF172A45),
        const Color(0xFF1F4068),
      ];
      iconColor = const Color(0xFF81D4FA);
      borderColor =
          const Color(0xFF4FC3F7).withValues(alpha: isHighlighted ? 0.9 : 0.45);
      glowColor =
          const Color(0xFF0288D1).withValues(alpha: isHighlighted ? 0.5 : 0.2);
      iconData = Icons.nightlight_round;
      break;
    case 'الشروق':
      gradientColors = [
        const Color(0xFFE65100),
        const Color(0xFFFF9800),
        const Color(0xFFFFD54F),
      ];
      iconColor = const Color(0xFFFFFDE7);
      borderColor = const Color(0xFFFFD54F)
          .withValues(alpha: isHighlighted ? 0.95 : 0.55);
      glowColor =
          const Color(0xFFFF8F00).withValues(alpha: isHighlighted ? 0.55 : 0.25);
      iconData = Icons.wb_twilight_rounded;
      break;
    case 'الظهر':
      gradientColors = [
        const Color(0xFF0277BD),
        const Color(0xFF039BE5),
        const Color(0xFF4FC3F7),
      ];
      iconColor = const Color(0xFFFFEE58);
      borderColor = const Color(0xFFFFF176)
          .withValues(alpha: isHighlighted ? 0.95 : 0.55);
      glowColor =
          const Color(0xFFFBC02D).withValues(alpha: isHighlighted ? 0.55 : 0.25);
      iconData = Icons.wb_sunny_rounded;
      break;
    case 'العصر':
      gradientColors = [
        const Color(0xFFBF360C),
        const Color(0xFFE64A19),
        const Color(0xFFFF8A65),
      ];
      iconColor = const Color(0xFFFFE082);
      borderColor = const Color(0xFFFFAB91)
          .withValues(alpha: isHighlighted ? 0.95 : 0.55);
      glowColor =
          const Color(0xFFE64A19).withValues(alpha: isHighlighted ? 0.55 : 0.25);
      iconData = Icons.light_mode_rounded;
      break;
    case 'المغرب':
      gradientColors = [
        const Color(0xFF4A148C),
        const Color(0xFFAD1457),
        const Color(0xFFF4511E),
      ];
      iconColor = const Color(0xFFFFE082);
      borderColor = const Color(0xFFFF8A80)
          .withValues(alpha: isHighlighted ? 0.95 : 0.55);
      glowColor =
          const Color(0xFFC2185B).withValues(alpha: isHighlighted ? 0.55 : 0.25);
      iconData = Icons.wb_twilight;
      break;
    case 'العشاء':
    default:
      gradientColors = [
        const Color(0xFF030814),
        const Color(0xFF0D1B2A),
        const Color(0xFF1B263B),
      ];
      iconColor = const Color(0xFFE1BEE7);
      borderColor =
          const Color(0xFF7986CB).withValues(alpha: isHighlighted ? 0.85 : 0.4);
      glowColor =
          const Color(0xFF3949AB).withValues(alpha: isHighlighted ? 0.5 : 0.2);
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
