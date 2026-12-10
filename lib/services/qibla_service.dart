import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/services.dart';

/// حسابات القبلة الفلكية الدقيقة بمعادلة الدائرة العظمى (Great-Circle Bearing)
class QiblaCalculator {
  static const double kaabaLat = 21.422487;
  static const double kaabaLng = 39.826206;
  static const double _earthRadiusKm = 6371.0088;

  static double _degToRad(double deg) => deg * math.pi / 180.0;
  static double _radToDeg(double rad) => rad * 180.0 / math.pi;

  /// حساب زاوية القبلة من الشمال الجغرافي الحقيقي باتجاه عقارب الساعة [0..360)
  static double calculateBearing(double lat, double lng) {
    final phi1 = _degToRad(lat);
    final phi2 = _degToRad(kaabaLat);
    final dLambda = _degToRad(kaabaLng - lng);

    final y = math.sin(dLambda) * math.cos(phi2);
    final x =
        math.cos(phi1) * math.sin(phi2) -
        math.sin(phi1) * math.cos(phi2) * math.cos(dLambda);

    final theta = _radToDeg(math.atan2(y, x));
    return (theta + 360.0) % 360.0;
  }

  /// حساب المسافة التقريبية إلى الكعبة المشرفة بالكيلومتر (Haversine)
  static double calculateDistanceKm(double lat, double lng) {
    final dLat = _degToRad(kaabaLat - lat);
    final dLng = _degToRad(kaabaLng - lng);
    final phi1 = _degToRad(lat);
    final phi2 = _degToRad(kaabaLat);

    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(phi1) *
            math.cos(phi2) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return _earthRadiusKm * c;
  }

  /// أقصر فرق زاوي بإشارة موجبة أو سالبة ضمن [-180, 180] لتفادي قفزة 0°/360°
  static double shortestAngleDelta(double fromDeg, double toDeg) {
    double diff = (toDeg - fromDeg + 540.0) % 360.0 - 180.0;
    if (diff < -180.0) diff += 360.0;
    return diff;
  }

  /// مرشّح تمرير منخفض زاوي (Angular Low-Pass Filter) يعالج التفاف 0°/360° بسلاسة
  static double smoothAngle(double previousDeg, double nextDeg, double alpha) {
    final delta = shortestAngleDelta(previousDeg, nextDeg);
    return (previousDeg + delta * alpha + 360.0) % 360.0;
  }
}

class QiblaSensorReading {
  final bool available;
  final double heading; // الشمال الجغرافي الحقيقي [0..360)
  final double declination;
  final int accuracy; // 0=غير موثوق، 1=منخفض، 2=متوسط، 3=عالٍ

  const QiblaSensorReading({
    required this.available,
    required this.heading,
    required this.declination,
    required this.accuracy,
  });

  bool get needsCalibration => available && accuracy <= 1;
}

class QiblaSensorService {
  static const EventChannel _channel =
      EventChannel('com.example.salati_app/qibla_sensor');

  static Stream<QiblaSensorReading> stream({
    required double lat,
    required double lng,
    double alt = 750.0,
  }) {
    return _channel
        .receiveBroadcastStream({'lat': lat, 'lng': lng, 'alt': alt})
        .map((dynamic raw) {
          if (raw is Map) {
            final available = raw['available'] == true;
            final heading = (raw['heading'] as num?)?.toDouble() ?? 0.0;
            final declination = (raw['declination'] as num?)?.toDouble() ?? 0.0;
            final accuracy = (raw['accuracy'] as num?)?.toInt() ?? 2;
            return QiblaSensorReading(
              available: available,
              heading: heading,
              declination: declination,
              accuracy: accuracy,
            );
          }
          return const QiblaSensorReading(
            available: false,
            heading: 0.0,
            declination: 0.0,
            accuracy: 0,
          );
        });
  }
}
