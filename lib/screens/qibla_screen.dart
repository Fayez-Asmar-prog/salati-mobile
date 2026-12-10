import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/app_settings.dart';
import '../services/qibla_service.dart';

/// شاشة بوصلة القبلة الهندسية عالية الدقة (دمج الحساسات + تصحيح الانحراف المغناطيسي)
class QiblaScreen extends StatefulWidget {
  final AppSettingsData settings;
  final bool isVisible;

  const QiblaScreen({
    super.key,
    required this.settings,
    required this.isVisible,
  });

  @override
  State<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends State<QiblaScreen> with WidgetsBindingObserver {
  StreamSubscription<QiblaSensorReading>? _sensorSub;
  bool _sensorAvailable = true;
  bool _hasFirstReading = false;
  double _smoothedHeading = 0.0;
  double _declination = 0.0;
  int _accuracy = 2;
  bool _alignedLatched = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.isVisible) {
      _startListening();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.isVisible) {
      if (_sensorSub == null) {
        _startListening();
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _stopListening();
    }
  }

  @override
  void didUpdateWidget(covariant QiblaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final coordsChanged =
        (oldWidget.settings.savedLat - widget.settings.savedLat).abs() > 0.001 ||
        (oldWidget.settings.savedLng - widget.settings.savedLng).abs() > 0.001;

    if (widget.isVisible && (!oldWidget.isVisible || coordsChanged)) {
      _stopListening();
      _startListening();
    } else if (!widget.isVisible && oldWidget.isVisible) {
      _stopListening();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopListening();
    super.dispose();
  }

  void _startListening() {
    _hasFirstReading = false;
    _alignedLatched = false;
    _sensorSub = QiblaSensorService.stream(
      lat: widget.settings.savedLat,
      lng: widget.settings.savedLng,
    ).listen(
      _onReading,
      onError: (_) {
        if (mounted) {
          setState(() => _sensorAvailable = false);
        }
      },
    );
  }

  void _stopListening() {
    _sensorSub?.cancel();
    _sensorSub = null;
  }

  void _onReading(QiblaSensorReading reading) {
    if (!mounted) return;
    if (!reading.available) {
      setState(() => _sensorAvailable = false);
      return;
    }

    final qiblaBearing = QiblaCalculator.calculateBearing(
      widget.settings.savedLat,
      widget.settings.savedLng,
    );

    final nextSmoothed = _hasFirstReading
        ? QiblaCalculator.smoothAngle(_smoothedHeading, reading.heading, 0.16)
        : reading.heading;

    final deltaAbs =
        QiblaCalculator.shortestAngleDelta(nextSmoothed, qiblaBearing).abs();

    // اهتزاز لطيف مرة واحدة فقط عند التطابق ضمن ±2° دون تكرار مزعج
    if (deltaAbs <= 2.0 && !_alignedLatched) {
      _alignedLatched = true;
      HapticFeedback.mediumImpact();
    } else if (deltaAbs >= 6.0 && _alignedLatched) {
      _alignedLatched = false;
    }

    setState(() {
      _sensorAvailable = true;
      _hasFirstReading = true;
      _smoothedHeading = nextSmoothed;
      _declination = reading.declination;
      _accuracy = reading.accuracy;
    });
  }

  String _directionGuidance(double deltaSigned) {
    final absVal = deltaSigned.abs();
    if (absVal <= 2.0) {
      return 'متطابق تماماً مع اتجاه القبلة';
    }
    if (deltaSigned > 0) {
      return 'أدر الهاتف نحو اليمين بمقدار ${absVal.round()}°';
    }
    return 'أدر الهاتف نحو اليسار بمقدار ${absVal.round()}°';
  }

  @override
  Widget build(BuildContext context) {
    final qiblaBearing = QiblaCalculator.calculateBearing(
      widget.settings.savedLat,
      widget.settings.savedLng,
    );
    final distanceKm = QiblaCalculator.calculateDistanceKm(
      widget.settings.savedLat,
      widget.settings.savedLng,
    );

    final signedDelta = _hasFirstReading
        ? QiblaCalculator.shortestAngleDelta(_smoothedHeading, qiblaBearing)
        : 0.0;
    final isAligned = _hasFirstReading && signedDelta.abs() <= 2.0;
    final needsCalibration = _sensorAvailable && _hasFirstReading && _accuracy <= 1;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        children: [
          // بطاقة الموقع وزاوية القبلة والمسافة
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFF0A172B).withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isAligned
                    ? Colors.greenAccent.withValues(alpha: 0.65)
                    : Colors.white.withValues(alpha: 0.12),
              ),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.location_on,
                      color: Colors.amberAccent,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        widget.settings.locationLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _buildMetricBox(
                        label: 'زاوية القبلة من الشمال',
                        value: '${qiblaBearing.toStringAsFixed(1)}°',
                        icon: Icons.explore_outlined,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildMetricBox(
                        label: 'المسافة للكعبة المشرفة',
                        value: '${distanceKm.round()} كم',
                        icon: Icons.mosque_outlined,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          if (needsCalibration) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF3E2D12).withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.amberAccent.withValues(alpha: 0.5),
                ),
              ),
              child: const Row(
                children: [
                  Icon(Icons.screen_rotation, color: Colors.amberAccent, size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'يُرجى تحريك الهاتف بشكل رقم 8 بعيداً عن المعادن للمعايرة',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 22),

          if (!_sensorAvailable)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: const Color(0xFF0A172B).withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.compass_calibration_outlined,
                    color: Colors.amberAccent,
                    size: 48,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'هذا الجهاز لا يحتوي على حساس بوصلة مغناطيسي',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'اتجاه القبلة الصحيح من الشمال الجغرافي الحقيقي هو ${qiblaBearing.toStringAsFixed(1)}° باتجاه عقارب الساعة.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            )
          else ...[
            // قرص البوصلة الفاخر
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF061121).withValues(alpha: 0.85),
                border: Border.all(
                  color: isAligned
                      ? Colors.greenAccent
                      : Colors.amberAccent.withValues(alpha: 0.45),
                  width: isAligned ? 3.5 : 2.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isAligned
                        ? Colors.greenAccent.withValues(alpha: 0.35)
                        : const Color(0xFF0E3B5C).withValues(alpha: 0.4),
                    blurRadius: isAligned ? 26 : 16,
                    spreadRadius: isAligned ? 3 : 1,
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // مؤشر أعلى الهاتف الثابت
                  Positioned(
                    top: 6,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isAligned ? Colors.greenAccent : Colors.amber,
                      ),
                    ),
                  ),

                  // القرص الدوّار المثبّت على الشمال الجغرافي الحقيقي
                  Transform.rotate(
                    angle: -_smoothedHeading * math.pi / 180.0,
                    child: CustomPaint(
                      size: const Size(256, 256),
                      painter: _CompassDialPainter(
                        qiblaBearingDeg: qiblaBearing,
                        isAligned: isAligned,
                      ),
                    ),
                  ),

                  // سهم الكعبة المشرفة المركزي (متمركز بدقة تامة بدون أي إزاحة أو تداخل مع الدائرة الوسطى)
                  Transform.rotate(
                    alignment: Alignment.center,
                    angle: signedDelta * math.pi / 180.0,
                    child: SizedBox.square(
                      dimension: 152,
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isAligned
                                ? const Color(0xFF1B5E20)
                                : const Color(0xFF132A4A),
                            border: Border.all(
                              color: isAligned
                                  ? Colors.greenAccent
                                  : Colors.amberAccent,
                              width: 1.8,
                            ),
                          ),
                          child: Center(
                            child: Icon(
                              Icons.navigation_rounded,
                              color: isAligned
                                  ? Colors.greenAccent
                                  : Colors.amberAccent,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // الدائرة المركزية للزاوية (متمركزة في مركز البوصلة بدقة تامة)
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isAligned
                          ? const Color(0xFF1B5E20)
                          : const Color(0xFF0B1C33),
                      border: Border.all(
                        color: isAligned
                            ? Colors.greenAccent
                            : Colors.amberAccent.withValues(alpha: 0.65),
                        width: 1.5,
                      ),
                    ),
                    child: Center(
                      child: isAligned
                          ? const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 32,
                            )
                          : Text(
                              '${_smoothedHeading.round()}°',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // بطاقة حالة التوجيه
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: isAligned
                    ? const Color(0xFF1B5E20).withValues(alpha: 0.78)
                    : const Color(0xFF0A172B).withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isAligned ? Colors.greenAccent : Colors.white12,
                  width: isAligned ? 1.5 : 1,
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isAligned
                            ? Icons.verified_rounded
                            : Icons.explore_rounded,
                        color: isAligned
                            ? Colors.greenAccent
                            : Colors.amberAccent,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _hasFirstReading
                              ? _directionGuidance(signedDelta)
                              : 'جارٍ قراءة حساسات البوصلة بدقة...',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'تصحيح الانحراف المغناطيسي تلقائياً: ${_declination >= 0 ? '+' : ''}${_declination.toStringAsFixed(1)}° • ضع الهاتف بشكل مسطّح وبعيداً عن المغناطيس',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMetricBox({
    required String label,
    required String value,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        children: [
          Icon(icon, color: Colors.amberAccent, size: 18),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white60,
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _CompassDialPainter extends CustomPainter {
  final double qiblaBearingDeg;
  final bool isAligned;

  _CompassDialPainter({
    required this.qiblaBearingDeg,
    required this.isAligned,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 12;

    final tickPaint = Paint()
      ..color = Colors.white24
      ..strokeWidth = 1.2;

    final majorTickPaint = Paint()
      ..color = Colors.amberAccent.withValues(alpha: 0.7)
      ..strokeWidth = 2.0;

    for (int deg = 0; deg < 360; deg += 10) {
      final rad = (deg - 90) * math.pi / 180.0;
      final isMajor = deg % 90 == 0;
      final len = isMajor ? 12.0 : (deg % 30 == 0 ? 8.0 : 5.0);
      final p1 = Offset(
        center.dx + (radius - len) * math.cos(rad),
        center.dy + (radius - len) * math.sin(rad),
      );
      final p2 = Offset(
        center.dx + radius * math.cos(rad),
        center.dy + radius * math.sin(rad),
      );
      canvas.drawLine(p1, p2, isMajor ? majorTickPaint : tickPaint);
    }

    // الاتجاهات الأصلية بالعربية الواضحة
    const cardinals = [
      (0, 'شمال', Colors.redAccent),
      (90, 'شرق', Colors.white70),
      (180, 'جنوب', Colors.white70),
      (270, 'غرب', Colors.white70),
    ];

    for (final item in cardinals) {
      final rad = (item.$1 - 90) * math.pi / 180.0;
      final pos = Offset(
        center.dx + (radius - 26) * math.cos(rad),
        center.dy + (radius - 26) * math.sin(rad),
      );
      final tp = TextPainter(
        text: TextSpan(
          text: item.$2,
          style: TextStyle(
            color: item.$3,
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
    }

    // علامة اتجاه الكعبة المشرفة على محيط القرص
    final qRad = (qiblaBearingDeg - 90) * math.pi / 180.0;
    final kaabaCenter = Offset(
      center.dx + (radius - 4) * math.cos(qRad),
      center.dy + (radius - 4) * math.sin(qRad),
    );
    final kaabaPaint = Paint()
      ..color = isAligned ? Colors.greenAccent : Colors.amberAccent;
    canvas.drawCircle(kaabaCenter, 7.5, kaabaPaint);

    final innerPaint = Paint()..color = const Color(0xFF061121);
    canvas.drawCircle(kaabaCenter, 3.2, innerPaint);
  }

  @override
  bool shouldRepaint(covariant _CompassDialPainter oldDelegate) {
    return oldDelegate.qiblaBearingDeg != qiblaBearingDeg ||
        oldDelegate.isAligned != isAligned;
  }
}
