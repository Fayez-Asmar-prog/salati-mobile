import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';

import '../models/app_settings.dart';
import '../services/hijri_helper.dart';
import '../services/notification_service.dart';
import '../services/update_service.dart';
import '../widgets/prayer_atmosphere_badge.dart';

/// شاشة الإعدادات الشاملة مع الحفظ التلقائي الفوري لجميع الخيارات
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
  bool _isPlayingPreview = false;
  bool _isCheckingUpdate = false;
  bool _isUpdatingLocation = false;
  bool _isClosing = false;
  String? _previewingPrayer;

  static String resolveFriendlyLocationLabel(double lat, double lng) {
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
      return '${closest.name} (تلقائي)';
    }
    return 'موقعك الحالي (${lat.toStringAsFixed(2)}، ${lng.toStringAsFixed(2)})';
  }

  @override
  void initState() {
    super.initState();
    settings = widget.initialSettings.clone();
    settings.selectedMethod =
        AppSettingsData.normalizeMethodName(settings.selectedMethod);
    if (!kCalculationMethods.contains(settings.selectedMethod)) {
      settings.selectedMethod = kCalculationMethods.first;
    }

    NotificationService().setPreviewCompleteCallback(() {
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
    NotificationService().setPreviewCompleteCallback(null);
    _stopPreviewSafely();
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
      unawaited(NotificationService().stopPreviewAthan());
    } catch (_) {}
  }

  Future<void> _refreshLocationInSettings() async {
    setState(() => _isUpdatingLocation = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        messenger.showSnackBar(
          const SnackBar(
            content: Directionality(
              textDirection: TextDirection.rtl,
              child: Text('يُرجى تفعيل خدمة الموقع في إعدادات الهاتف أولاً.'),
            ),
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
            content: Directionality(
              textDirection: TextDirection.rtl,
              child: Text('لم يتم منح إذن الموقع الجغرافي للتطبيق.'),
            ),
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
      final label = resolveFriendlyLocationLabel(pos.latitude, pos.longitude);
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
          content: Directionality(
            textDirection: TextDirection.rtl,
            child: Text('✅ تم تحديث موقعك بدقة: $label'),
          ),
          backgroundColor: const Color(0xFF1B5E20),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Directionality(
            textDirection: TextDirection.rtl,
            child: Text('تعذر الحصول على إشارة الموقع حالياً، يمكنك اختيار مدينتك يدوياً.'),
          ),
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
        await NotificationService().stopPreviewAthan();
        if (mounted) {
          setState(() {
            _isPlayingPreview = false;
            _previewingPrayer = null;
          });
        }
        return;
      }

      final mode = settings.prayerModes[prayerName] ?? settings.athanMode;
      if (mode == 'صامت (اهتزاز فقط)') {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Directionality(
                textDirection: TextDirection.rtl,
                child: Text('هذه الصلاة مضبوطة على وضع صامت بدون صوت.'),
              ),
              backgroundColor: Colors.orangeAccent,
              duration: Duration(seconds: 2),
            ),
          );
        }
        return;
      }

      final voice =
          settings.prayerVoices[prayerName] ?? settings.selectedAthanVoice;
      final vol =
          ((settings.prayerVolumes[prayerName] ?? 100) / 100.0).clamp(0.1, 1.0);

      final rawVoiceKey = mode == 'تكبير فقط (الله أكبر مرتين)'
          ? 'athan_takbeer'
          : (kVoiceRawMap[voice] ??
              NotificationService.resolveNativeVoiceKey(
                prayerName: prayerName,
                voiceName: voice,
                athanMode: mode,
              ));

      final started = await NotificationService().playPreviewAthan(
        voiceName: rawVoiceKey,
        volume: vol,
      );
      if (mounted) {
        setState(() {
          _isPlayingPreview = started;
          _previewingPrayer = started ? prayerName : null;
        });
      }
    } catch (e) {
      debugPrint('Error previewing prayer athan: $e');
    }
  }

  Future<void> _shareAppAsCharity() async {
    const shareText =
        '🕌 تطبيق صلاتي — صدقة جارية بدون إعلانات مزعجة\n\n'
        '• مواقيت صلاة دقيقة وأذان موثوق يعمل حتى والشاشة مقفلة\n'
        '• أذكار الصباح والمساء الموثّقة والمسبحة الذكية\n'
        '• بوصلة قبلة عالية الدقة وإشعار ثابت للعدّ التنازلي\n\n'
        'حمّله مجاناً من الموقع الرسمي:\n'
        '$officialWebsiteUrl\n\n'
        'الدالّ على الخير كفاعله 🤍';

    await SharePlus.instance.share(ShareParams(text: shareText));
  }

  void _showDndPermissionDialog() {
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
          title: const Row(
            children: [
              Icon(
                Icons.do_not_disturb_on_total_silence,
                color: Colors.orangeAccent,
                size: 26,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'صلاحية الوضع الصامت التلقائي',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: const Text(
            'ليتمكن التطبيق من تحويل هاتفك تلقائياً للوضع الصامت وقت الصلاة وإعادته للعام بعدها، يحتاج النظام منك تفعيل إذن «الوصول إلى عدم الإزعاج».\n\nاضغط على الزر أدناه لتفعيل الإذن من إعدادات الهاتف.',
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
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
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

  void _showTestAthanDialog() {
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
          title: const Row(
            children: [
              Icon(
                Icons.notifications_active,
                color: Colors.amberAccent,
                size: 26,
              ),
              SizedBox(width: 8),
              Text(
                'تجربة تنبيه الأذان',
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
            children: [
              const Text(
                'اختر طريقة تجربة صوت الأذان والتنبيه:',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
              const SizedBox(height: 14),
              ListTile(
                tileColor: Colors.white.withValues(alpha: 0.06),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: Colors.greenAccent, width: 1),
                ),
                leading: const Icon(
                  Icons.play_circle_fill,
                  color: Colors.greenAccent,
                  size: 32,
                ),
                title: const Text(
                  '١. تجربة فورية الآن',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                subtitle: const Text(
                  'سيصدح صوت الأذان وتظهر شاشة التنبيه في نفس اللحظة',
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  final testMode = settings.prayerModes['الظهر'] ?? 'أذان كامل';
                  final testVoiceLabel =
                      settings.prayerVoices['الظهر'] ??
                      settings.selectedAthanVoice;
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
                        content: Directionality(
                          textDirection: TextDirection.rtl,
                          child: Text(
                            '🔔 تم تشغيل الأذان عبر النظام الموحّد (اضغط أي زر لإيقافه).',
                          ),
                        ),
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
                leading: const Icon(
                  Icons.screen_lock_portrait,
                  color: Colors.amberAccent,
                  size: 32,
                ),
                title: const Text(
                  '٢. تجربة مع قفل الشاشة (بعد ٥ ثوانٍ)',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                subtitle: const Text(
                  'اضغط هنا وأقفل شاشة هاتفك لاختبار الأذان في الخلفية',
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  final testMode = settings.prayerModes['الظهر'] ?? 'أذان كامل';
                  final testVoiceLabel =
                      settings.prayerVoices['الظهر'] ??
                      settings.selectedAthanVoice;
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
                        content: Directionality(
                          textDirection: TextDirection.rtl,
                          child: Text(
                            'أقفل شاشة هاتفك الآن! سيبدأ الأذان بعد ٥ ثوانٍ.',
                          ),
                        ),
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
                leading: const Icon(
                  Icons.settings_suggest,
                  color: Colors.lightBlueAccent,
                  size: 32,
                ),
                title: const Text(
                  '٣. دليل عمل الأذان والشاشة مغلقة',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                subtitle: const Text(
                  'خطوات مهمة لهواتف شاومي وسامسونج وهواوي لضمان صدور الصوت دائماً',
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
          title: const Row(
            children: [
              Icon(Icons.battery_alert, color: Colors.orangeAccent, size: 26),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'إعدادات عمل الأذان بدون انقطاع',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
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
                  'لضمان أن يُرفع الأذان في وقته تماماً حتى وشاشة هاتفك مغلقة والتطبيق مغلق نهائياً:',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 12),
                _buildGuideItem(
                  '١. إلغاء قيود البطارية (مهم جداً):',
                  'ادخل لإعدادات التطبيق واضبط استخدام البطارية على (بلا قيود) حتى لا يوقف النظام الأذان.',
                ),
                const SizedBox(height: 8),
                _buildGuideItem(
                  '٢. التشغيل التلقائي (لهواتف شاومي وسامسونج وهواوي):',
                  'فعّل خيار (التشغيل التلقائي) للتطبيق لكي يعمل في الخلفية تلقائياً.',
                ),
                const SizedBox(height: 8),
                _buildGuideItem(
                  '٣. إذن المنبهات والتذكيرات الدقيقة:',
                  'تأكد من السماح للتطبيق بإطلاق التنبيهات الدقيقة في الوقت المحدد.',
                ),
                const SizedBox(height: 8),
                _buildGuideItem(
                  '٤. صوت الهاتف وشاشة القفل:',
                  'تأكد من السماح بإشعارات شاشة القفل لكي تظهر شاشة الأذان بوضوح.',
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
              label: const Text('فتح إعدادات التطبيق'),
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
    showDialog<void>(
      context: context,
      builder: (ctx) => _AdjustmentInputDialog(
        prayerName: prayerName,
        initialValue: currentValue,
        onValueChanged: (val) {
          _updateAndSave(() {
            settings.prayerAdjustments[prayerName] = val;
          });
        },
      ),
    ).then((_) {
      unawaited(_saveSettingsNow());
    });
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

  Widget _buildGlassCard({required List<Widget> children}) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF091426).withValues(alpha: 0.72),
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
      activeTrackColor: const Color(0xFF2E7D32),
      inactiveThumbColor: Colors.white60,
      inactiveTrackColor: const Color(0xFF1A2639),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return Colors.greenAccent.withValues(alpha: 0.65);
        }
        return Colors.white24;
      }),
      title: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          color: Colors.white,
          fontSize: 14,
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
      await NotificationService()
          .stopPreviewAthan()
          .timeout(const Duration(milliseconds: 500));
    } catch (_) {}
    await _saveSettingsNow();
    if (mounted) {
      Navigator.of(context).pop<AppSettingsData>(settings);
    }
  }

  @override
  Widget build(BuildContext context) {
    final previewHijri = HijriCalendarHelper.getHijriDate(
      DateTime.now(),
      dayAdjustment: settings.hijriAdjustment,
    ).hijriFormatted;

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
                        // 1. الموقع وطريقة الحساب والتاريخ الهجري
                        _buildSectionTitle(
                          'الموقع وطريقة الحساب والتقويم الهجري',
                          Icons.location_on_outlined,
                        ),
                        _buildGlassCard(
                          children: [
                            _buildCustomSwitch(
                              title: 'تحديد الموقع تلقائياً',
                              subtitle: settings.autoLocation
                                  ? 'الموقع الحالي: ${settings.locationLabel}'
                                  : 'اختر مدينتك يدوياً من القائمة أدناه',
                              value: settings.autoLocation,
                              onChanged: (val) {
                                _updateAndSave(() {
                                  settings.autoLocation = val;
                                  if (!val &&
                                      !kPresetCities.any(
                                        (c) => c.name == settings.locationLabel,
                                      )) {
                                    final stripped = settings.locationLabel
                                        .replaceAll(' (تلقائي)', '')
                                        .replaceAll(' (GPS)', '');
                                    final matched = kPresetCities.where(
                                      (c) => c.name == stripped,
                                    );
                                    final targetCity = matched.isNotEmpty
                                        ? matched.first
                                        : kPresetCities.first;
                                    settings.savedLat = targetCity.lat;
                                    settings.savedLng = targetCity.lng;
                                    settings.locationLabel = targetCity.name;
                                  }
                                });
                                if (val) {
                                  _refreshLocationInSettings();
                                }
                              },
                            ),
                            if (settings.autoLocation) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  12,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'الإحداثيات: ${settings.savedLat.toStringAsFixed(3)}، ${settings.savedLng.toStringAsFixed(3)}',
                                        style: const TextStyle(
                                          color: Colors.white54,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.amberAccent,
                                        side: const BorderSide(
                                          color: Colors.amberAccent,
                                          width: 1,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                      ),
                                      icon: _isUpdatingLocation
                                          ? const SizedBox(
                                              width: 14,
                                              height: 14,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.amberAccent,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.my_location,
                                              size: 15,
                                            ),
                                      label: Text(
                                        _isUpdatingLocation
                                            ? 'جارٍ التحديد...'
                                            : 'تحديث الموقع الآن',
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                      onPressed: _isUpdatingLocation
                                          ? null
                                          : _refreshLocationInSettings,
                                    ),
                                  ],
                                ),
                              ),
                            ] else ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  12,
                                ),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.06),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.white12),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      isExpanded: true,
                                      dropdownColor: const Color(0xFF091426),
                                      value: kPresetCities.any(
                                        (c) => c.name == settings.locationLabel,
                                      )
                                          ? settings.locationLabel
                                          : kPresetCities.first.name,
                                      icon: const Icon(
                                        Icons.location_city,
                                        color: Colors.amberAccent,
                                        size: 18,
                                      ),
                                      items: [
                                        for (final city in kPresetCities)
                                          DropdownMenuItem(
                                            value: city.name,
                                            child: Text(
                                              city.name,
                                              style: const TextStyle(
                                                fontSize: 13,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                      ],
                                      onChanged: (val) {
                                        if (val != null) {
                                          final chosen = kPresetCities
                                              .firstWhere((c) => c.name == val);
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
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(
                                        Icons.public,
                                        color: Colors.amberAccent,
                                        size: 18,
                                      ),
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
                                    style: TextStyle(
                                      color: Colors.white60,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.06,
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: Colors.white12),
                                    ),
                                    child: DropdownButtonHideUnderline(
                                      child: DropdownButton<String>(
                                        isExpanded: true,
                                        dropdownColor: const Color(0xFF091426),
                                        value: settings.selectedMethod,
                                        icon: const Icon(
                                          Icons.arrow_drop_down,
                                          color: Colors.amberAccent,
                                        ),
                                        items: [
                                          for (final method
                                              in kCalculationMethods)
                                            DropdownMenuItem(
                                              value: method,
                                              child: Text(
                                                method,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                        ],
                                        onChanged: (val) {
                                          if (val != null) {
                                            _updateAndSave(
                                              () =>
                                                  settings.selectedMethod = val,
                                            );
                                          }
                                        },
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Divider(color: Colors.white10, height: 1),
                            // تعديل التاريخ الهجري (-2 إلى +2 يوم)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'تعديل التاريخ الهجري (رؤية الهلال)',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white,
                                            fontSize: 14,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'التاريخ الحالي: $previewHijri',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Colors.amberAccent,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.08,
                                      ),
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
                                            if (settings.hijriAdjustment > -2) {
                                              _updateAndSave(
                                                () =>
                                                    settings.hijriAdjustment--,
                                              );
                                            }
                                          },
                                        ),
                                        Text(
                                          settings.hijriAdjustment == 0
                                              ? '0 يوم'
                                              : settings.hijriAdjustment > 0
                                              ? '+${settings.hijriAdjustment}'
                                              : '${settings.hijriAdjustment}',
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
                                            if (settings.hijriAdjustment < 2) {
                                              _updateAndSave(
                                                () =>
                                                    settings.hijriAdjustment++,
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
                          ],
                        ),

                        // 2. التنبيهات والأذان (النظام الموحد)
                        _buildSectionTitle(
                          'التنبيهات والأذان (النظام الموحّد)',
                          Icons.notifications_active_outlined,
                        ),
                        _buildGlassCard(
                          children: [
                            _buildCustomSwitch(
                              title: 'تفعيل تنبيهات الصلاة والأذان',
                              subtitle:
                                  'تشغيل نظام الأذان الموحّد عند دخول وقت الصلاة',
                              value: settings.athanSound,
                              onChanged: (val) => _updateAndSave(
                                () => settings.athanSound = val,
                              ),
                            ),
                            const Divider(color: Colors.white10, height: 1),
                            _buildCustomSwitch(
                              title: 'الاهتزاز مع الأذان',
                              subtitle: 'اهتزاز الجهاز عند دخول وقت الصلاة',
                              value: settings.vibration,
                              onChanged: (val) => _updateAndSave(
                                () => settings.vibration = val,
                              ),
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
                                      color: Colors.white.withValues(
                                        alpha: 0.08,
                                      ),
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
                                                () =>
                                                    settings.reminderMinutes--,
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
                                                () =>
                                                    settings.reminderMinutes++,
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
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  12,
                                  16,
                                  8,
                                ),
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
                                        for (final quickMode in kAthanModes)
                                          ActionChip(
                                            backgroundColor: Colors.white
                                                .withValues(alpha: 0.08),
                                            side: const BorderSide(
                                              color: Colors.white24,
                                            ),
                                            label: Text(
                                              'الكل: ${quickMode == 'أذان كامل' ? 'أذان كامل' : quickMode.startsWith('تكبير') ? 'تكبير فقط' : 'صامت'}',
                                              style: const TextStyle(
                                                color: Colors.amberAccent,
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            onPressed: () {
                                              _stopPreviewSafely();
                                              _updateAndSave(() {
                                                settings.athanMode = quickMode;
                                                for (final p in [
                                                  'الفجر',
                                                  'الظهر',
                                                  'العصر',
                                                  'المغرب',
                                                  'العشاء',
                                                ]) {
                                                  settings.prayerModes[p] =
                                                      quickMode;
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
                              for (final pName in [
                                'الفجر',
                                'الظهر',
                                'العصر',
                                'المغرب',
                                'العشاء',
                              ]) ...[
                                const Divider(color: Colors.white10, height: 1),
                                Theme(
                                  data: Theme.of(context).copyWith(
                                    dividerColor: Colors.transparent,
                                  ),
                                  child: ExpansionTile(
                                    iconColor: Colors.amberAccent,
                                    collapsedIconColor: Colors.white70,
                                    leading: buildPrayerAtmosphereBadge(
                                      pName,
                                      size: 34,
                                    ),
                                    title: Text(
                                      'أذان صلاة $pName',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                    subtitle: Text(
                                      '${settings.prayerModes[pName] ?? settings.athanMode} • الصوت: ${settings.prayerVolumes[pName] ?? 100}%',
                                      style: const TextStyle(
                                        color: Colors.white60,
                                        fontSize: 12,
                                      ),
                                    ),
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 8,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                const Text(
                                                  'نوع الأذان:',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 13,
                                                  ),
                                                ),
                                                DropdownButtonHideUnderline(
                                                  child: DropdownButton<String>(
                                                    dropdownColor: const Color(
                                                      0xFF091426,
                                                    ),
                                                    icon: const Icon(
                                                      Icons.arrow_drop_down,
                                                      color: Colors.white,
                                                    ),
                                                    value:
                                                        settings
                                                            .prayerModes[pName] ??
                                                        settings.athanMode,
                                                    items: [
                                                      for (final mode
                                                          in kAthanModes)
                                                        DropdownMenuItem(
                                                          value: mode,
                                                          child: Text(
                                                            mode,
                                                            style:
                                                                const TextStyle(
                                                                  fontSize: 12,
                                                                  color: Colors
                                                                      .white,
                                                                ),
                                                          ),
                                                        ),
                                                    ],
                                                    onChanged: (val) {
                                                      if (val != null) {
                                                        _stopPreviewSafely();
                                                        _updateAndSave(() {
                                                          settings.prayerModes[pName] =
                                                              val;
                                                          _isPlayingPreview =
                                                              false;
                                                          _previewingPrayer =
                                                              null;
                                                        });
                                                      }
                                                    },
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            if ((settings.prayerModes[pName] ??
                                                        settings.athanMode) !=
                                                    'صامت (اهتزاز فقط)' &&
                                                (settings.prayerModes[pName] ??
                                                        settings.athanMode) !=
                                                    'تكبير فقط (الله أكبر مرتين)') ...[
                                              Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment
                                                        .spaceBetween,
                                                children: [
                                                  const Text(
                                                    'صوت المؤذن:',
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                  DropdownButtonHideUnderline(
                                                    child: DropdownButton<String>(
                                                      dropdownColor:
                                                          const Color(
                                                            0xFF091426,
                                                          ),
                                                      icon: const Icon(
                                                        Icons.arrow_drop_down,
                                                        color: Colors.white,
                                                      ),
                                                      value:
                                                          settings
                                                              .prayerVoices[pName] ??
                                                          settings
                                                              .selectedAthanVoice,
                                                      items: [
                                                        for (final voice
                                                            in kVoiceRawMap
                                                                .keys)
                                                          DropdownMenuItem(
                                                            value: voice,
                                                            child: SizedBox(
                                                              width: 170,
                                                              child: Text(
                                                                voice,
                                                                style:
                                                                    const TextStyle(
                                                                      fontSize:
                                                                          12,
                                                                      color: Colors
                                                                          .white,
                                                                    ),
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                              ),
                                                            ),
                                                          ),
                                                      ],
                                                      onChanged: (val) {
                                                        if (val != null) {
                                                          _stopPreviewSafely();
                                                          _updateAndSave(() {
                                                            settings.prayerVoices[pName] =
                                                                val;
                                                            if (pName !=
                                                                'الفجر') {
                                                              settings.selectedAthanVoice =
                                                                  val;
                                                            }
                                                            _isPlayingPreview =
                                                                false;
                                                            _previewingPrayer =
                                                                null;
                                                          });
                                                        }
                                                      },
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                            ],
                                            if ((settings.prayerModes[pName] ??
                                                    settings.athanMode) !=
                                                'صامت (اهتزاز فقط)') ...[
                                              Row(
                                                children: [
                                                  const Text(
                                                    'مستوى الصوت:',
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    '${settings.prayerVolumes[pName] ?? 100}%',
                                                    style: const TextStyle(
                                                      color: Colors.amberAccent,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                  Expanded(
                                                    child: Slider(
                                                      value:
                                                          (settings.prayerVolumes[pName] ??
                                                                  100)
                                                              .toDouble(),
                                                      min: 10,
                                                      max: 100,
                                                      divisions: 18,
                                                      activeColor:
                                                          Colors.amberAccent,
                                                      inactiveColor:
                                                          Colors.white24,
                                                      onChanged: (val) {
                                                        _updateAndSave(() {
                                                          settings.prayerVolumes[pName] =
                                                              val.round();
                                                        });
                                                      },
                                                      onChangeEnd: (_) {
                                                        unawaited(
                                                          _saveSettingsNow(),
                                                        );
                                                      },
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              Align(
                                                alignment: Alignment.centerLeft,
                                                child: TextButton.icon(
                                                  style: TextButton.styleFrom(
                                                    foregroundColor:
                                                        Colors.greenAccent,
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 12,
                                                          vertical: 4,
                                                        ),
                                                  ),
                                                  icon: Icon(
                                                    _isPlayingPreview &&
                                                            _previewingPrayer ==
                                                                pName
                                                        ? Icons.stop_circle
                                                        : Icons
                                                              .play_circle_fill,
                                                    size: 20,
                                                  ),
                                                  label: Text(
                                                    _isPlayingPreview &&
                                                            _previewingPrayer ==
                                                                pName
                                                        ? 'إيقاف المعاينة'
                                                        : 'معاينة صوت أذان $pName',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                  onPressed: () =>
                                                      _previewPrayerAthan(
                                                        pName,
                                                      ),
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

                        // 2.1 الإشعار الثابت والتذكيرات الإيمانية وسجل الصلوات
                        _buildSectionTitle(
                          'الإشعار الثابت والتذكيرات الإيمانية',
                          Icons.auto_awesome_outlined,
                        ),
                        _buildGlassCard(
                          children: [
                            _buildCustomSwitch(
                              title: 'إشعار ثابت بالعدّ التنازلي للصلاة القادمة',
                              subtitle:
                                  'عرض عدّاد حي وهادئ في شريط الإشعارات بدون صوت ولا استهلاك للبطارية',
                              value: settings.ongoingCountdownEnabled,
                              onChanged: (val) {
                                _updateAndSave(
                                  () => settings.ongoingCountdownEnabled = val,
                                );
                                unawaited(
                                  NotificationService()
                                      .setOngoingCountdownEnabled(val),
                                );
                              },
                            ),
                            const Divider(color: Colors.white10, height: 1),
                            _buildCustomSwitch(
                              title: 'إظهار سجل الصلوات اليومي',
                              subtitle:
                                  'شريط خاص ومحلي على جهازك فقط لمتابعة صلواتك الخمس اليومية',
                              value: settings.showDailyPrayerLog,
                              onChanged: (val) => _updateAndSave(
                                () => settings.showDailyPrayerLog = val,
                              ),
                            ),
                            const Divider(color: Colors.white10, height: 1),
                            _buildCustomSwitch(
                              title: 'تذكير أذكار الصباح',
                              subtitle: 'تنبيه هادئ بعد صلاة الفجر بـ ٢٠ دقيقة',
                              value: settings.morningAdhkarReminderEnabled,
                              onChanged: (val) => _updateAndSave(
                                () =>
                                    settings.morningAdhkarReminderEnabled = val,
                              ),
                            ),
                            const Divider(color: Colors.white10, height: 1),
                            _buildCustomSwitch(
                              title: 'تذكير أذكار المساء',
                              subtitle: 'تنبيه هادئ بعد صلاة العصر بـ ٢٠ دقيقة',
                              value: settings.eveningAdhkarReminderEnabled,
                              onChanged: (val) => _updateAndSave(
                                () =>
                                    settings.eveningAdhkarReminderEnabled = val,
                              ),
                            ),
                            const Divider(color: Colors.white10, height: 1),
                            _buildCustomSwitch(
                              title: 'تذكير صيام الاثنين والخميس',
                              subtitle:
                                  'إشعار هادئ مساء الأحد والأربعاء الساعة ٨:٠٠ مساءً',
                              value: settings.sunnahFastingReminderEnabled,
                              onChanged: (val) => _updateAndSave(
                                () =>
                                    settings.sunnahFastingReminderEnabled = val,
                              ),
                            ),
                            const Divider(color: Colors.white10, height: 1),
                            _buildCustomSwitch(
                              title: 'تذكير صيام الأيام البيض (١٣ - ١٤ - ١٥ هجرياً)',
                              subtitle:
                                  'إشعار هادئ مساء أيام ١٢ و١٣ و١٤ هجرياً الساعة ٨:٠٠ مساءً',
                              value: settings.whiteDaysReminderEnabled,
                              onChanged: (val) => _updateAndSave(
                                () => settings.whiteDaysReminderEnabled = val,
                              ),
                            ),
                            const Divider(color: Colors.white10, height: 1),
                            _buildCustomSwitch(
                              title: 'تذكير ساعة الاستجابة يوم الجمعة',
                              subtitle:
                                  'إشعار هادئ قبل مغرب يوم الجمعة بساعة لاغتنام الدعاء',
                              value: settings.fridayResponseHourReminderEnabled,
                              onChanged: (val) => _updateAndSave(
                                () =>
                                    settings.fridayResponseHourReminderEnabled =
                                        val,
                              ),
                            ),
                            const Divider(color: Colors.white10, height: 1),
                            _buildCustomSwitch(
                              title: 'تذكير دوري بالذكر والاستغفار',
                              subtitle: settings.periodicDhikrEnabled
                                  ? 'إشعار هادئ بأذكار واستغفار موثّق كل ${settings.periodicDhikrIntervalHours == 1 ? 'ساعة' : settings.periodicDhikrIntervalHours == 2 ? 'ساعتين' : '${settings.periodicDhikrIntervalHours} ساعات'}'
                                  : 'مُعطّل حالياً — فعّله لتصلك تذكيرات هادئة بذكر الله',
                              value: settings.periodicDhikrEnabled,
                              onChanged: (val) => _updateAndSave(
                                () => settings.periodicDhikrEnabled = val,
                              ),
                            ),
                            if (settings.periodicDhikrEnabled) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  10,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'تكرار التذكير الدوري:',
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
                                        for (final item in const [
                                          (1, 'كل ساعة'),
                                          (2, 'كل ساعتين'),
                                          (3, 'كل ٣ ساعات'),
                                          (4, 'كل ٤ ساعات'),
                                        ])
                                          ChoiceChip(
                                            selected:
                                                settings
                                                    .periodicDhikrIntervalHours ==
                                                item.$1,
                                            selectedColor: const Color(
                                              0xFF1B5E20,
                                            ),
                                            backgroundColor: Colors.white
                                                .withValues(alpha: 0.06),
                                            side: BorderSide(
                                              color:
                                                  settings
                                                          .periodicDhikrIntervalHours ==
                                                      item.$1
                                                  ? Colors.greenAccent
                                                  : Colors.white24,
                                            ),
                                            label: Text(
                                              item.$2,
                                              style: TextStyle(
                                                color:
                                                    settings
                                                            .periodicDhikrIntervalHours ==
                                                        item.$1
                                                    ? Colors.white
                                                    : Colors.white70,
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            onSelected: (_) => _updateAndSave(
                                              () =>
                                                  settings
                                                          .periodicDhikrIntervalHours =
                                                      item.$1,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const Divider(color: Colors.white10, height: 1),
                              _buildCustomSwitch(
                                title: 'عدم الإزعاج ليلاً (١١ م - ٧ ص)',
                                subtitle:
                                    'إيقاف إشعارات الذكر الدوري تلقائياً أثناء ساعات النوم',
                                value: settings.periodicDhikrNightQuietEnabled,
                                onChanged: (val) => _updateAndSave(
                                  () =>
                                      settings.periodicDhikrNightQuietEnabled =
                                          val,
                                ),
                              ),
                            ],
                          ],
                        ),

                        // 2.2 نظام الوضع الصامت التلقائي
                        _buildSectionTitle(
                          'نظام الوضع الصامت التلقائي أثناء الصلاة',
                          Icons.do_not_disturb_on_total_silence,
                        ),
                        _buildGlassCard(
                          children: [
                            _buildCustomSwitch(
                              title: 'تحويل الهاتف للصامت وقت الصلاة تلقائياً',
                              subtitle:
                                  'كتم صوت رنين الهاتف والتنبيهات أثناء الصلاة لمنع التشويش',
                              value: settings.autoSilentEnabled,
                              onChanged: (val) async {
                                if (val) {
                                  final hasPerm = await NotificationService()
                                      .checkDndPermission();
                                  if (!hasPerm && mounted) {
                                    _showDndPermissionDialog();
                                  }
                                }
                                _updateAndSave(
                                  () => settings.autoSilentEnabled = val,
                                );
                              },
                            ),
                            if (settings.autoSilentEnabled) ...[
                              const Divider(color: Colors.white10, height: 1),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'مدة البقاء في الوضع الصامت بعد الأذان:',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.08,
                                        ),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: Colors.white12,
                                        ),
                                      ),
                                      child: DropdownButtonHideUnderline(
                                        child: DropdownButton<int>(
                                          dropdownColor: const Color(
                                            0xFF091426,
                                          ),
                                          icon: const Icon(
                                            Icons.arrow_drop_down,
                                            color: Colors.amberAccent,
                                          ),
                                          isExpanded: true,
                                          value: settings.autoSilentDuration,
                                          items: const [
                                            DropdownMenuItem(
                                              value: 15,
                                              child: Text(
                                                'لمدة ١٥ دقيقة ثم العودة للعام تلقائياً',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                            DropdownMenuItem(
                                              value: 20,
                                              child: Text(
                                                'لمدة ٢٠ دقيقة (مستحسن) ثم العودة للعام',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                            DropdownMenuItem(
                                              value: 30,
                                              child: Text(
                                                'لمدة ٣٠ دقيقة ثم العودة للعام تلقائياً',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                            DropdownMenuItem(
                                              value: 45,
                                              child: Text(
                                                'لمدة ٤٥ دقيقة ثم العودة للعام تلقائياً',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                            DropdownMenuItem(
                                              value: 0,
                                              child: Text(
                                                'إبقاء الصامت حتى تقوم بإرجاعه يدوياً',
                                                style: TextStyle(
                                                  color: Colors.amberAccent,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          ],
                                          onChanged: (val) {
                                            if (val != null) {
                                              _updateAndSave(
                                                () =>
                                                    settings.autoSilentDuration =
                                                        val,
                                              );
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
                                              foregroundColor:
                                                  Colors.amberAccent,
                                              side: const BorderSide(
                                                color: Colors.amberAccent,
                                                width: 1,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 8,
                                                  ),
                                            ),
                                            icon: const Icon(
                                              Icons.security,
                                              size: 16,
                                            ),
                                            label: const Text(
                                              'فحص إذن الصامت',
                                              style: TextStyle(fontSize: 12),
                                            ),
                                            onPressed: () async {
                                              final messenger =
                                                  ScaffoldMessenger.of(context);
                                              final granted =
                                                  await NotificationService()
                                                      .checkDndPermission();
                                              if (!granted) {
                                                if (mounted) {
                                                  _showDndPermissionDialog();
                                                }
                                              } else {
                                                messenger.showSnackBar(
                                                  const SnackBar(
                                                    content: Directionality(
                                                      textDirection:
                                                          TextDirection.rtl,
                                                      child: Text(
                                                        '✅ صلاحية الوضع الصامت مفعّلة وجاهزة.',
                                                      ),
                                                    ),
                                                    backgroundColor: Color(
                                                      0xFF1B5E20,
                                                    ),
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
                                              backgroundColor: Colors.white
                                                  .withValues(alpha: 0.1),
                                              foregroundColor: Colors.white,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 8,
                                                  ),
                                            ),
                                            icon: const Icon(
                                              Icons.volume_up,
                                              size: 16,
                                            ),
                                            label: const Text(
                                              'إرجاع للعام الآن',
                                              style: TextStyle(fontSize: 12),
                                            ),
                                            onPressed: () async {
                                              final messenger =
                                                  ScaffoldMessenger.of(context);
                                              await NotificationService()
                                                  .restoreRingerMode();
                                              messenger.showSnackBar(
                                                const SnackBar(
                                                  content: Directionality(
                                                    textDirection:
                                                        TextDirection.rtl,
                                                    child: Text(
                                                      '🔔 تم إرجاع الهاتف إلى وضع الرنين العام.',
                                                    ),
                                                  ),
                                                  backgroundColor: Color(
                                                    0xFF1B5E20,
                                                  ),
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
                          'مؤقت وتنبيه الإقامة',
                          Icons.timer_outlined,
                        ),
                        _buildGlassCard(
                          children: [
                            _buildCustomSwitch(
                              title: 'تفعيل مؤقت وتنبيه وقت الإقامة',
                              subtitle:
                                  'بدء مؤقت بعد الأذان وتنبيهك عند حلول وقت إقامة الصلاة',
                              value: settings.iqamaEnabled,
                              onChanged: (val) => _updateAndSave(
                                () => settings.iqamaEnabled = val,
                              ),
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
                                      Icon(
                                        Icons.info_outline,
                                        color: Colors.amberAccent,
                                        size: 20,
                                      ),
                                      SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'حدّد وقت الإقامة لكل صلاة (١ إلى ٣٠ دقيقة). عند انتهاء المؤقت سيصدر التطبيق تنبيهاً خفيفاً وإشعاراً بإقامة الصلاة.',
                                          style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11,
                                            height: 1.4,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              for (final pName in [
                                'الفجر',
                                'الظهر',
                                'العصر',
                                'المغرب',
                                'العشاء',
                              ]) ...[
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'إقامة صلاة $pName:',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Container(
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: 0.08,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          border: Border.all(
                                            color: Colors.white12,
                                          ),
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
                                                final cur =
                                                    settings.prayerIqamaMinutes[pName] ??
                                                    20;
                                                if (cur > 1) {
                                                  _updateAndSave(() {
                                                    settings.prayerIqamaMinutes[pName] =
                                                        cur - 1;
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
                                              icon: const Icon(
                                                Icons.add,
                                                size: 18,
                                                color: Colors.white,
                                              ),
                                              onPressed: () {
                                                final cur =
                                                    settings.prayerIqamaMinutes[pName] ??
                                                    20;
                                                if (cur < 30) {
                                                  _updateAndSave(() {
                                                    settings.prayerIqamaMinutes[pName] =
                                                        cur + 1;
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
                                if (pName != 'العشاء')
                                  const Divider(
                                    color: Colors.white10,
                                    height: 1,
                                  ),
                              ],
                            ],
                          ],
                        ),

                        // 3. خيارات الاستخدام واختبار التنبيه
                        _buildSectionTitle(
                          'خيارات الاستخدام واختبار التنبيه',
                          Icons.tune,
                        ),
                        Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1B5E20),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                vertical: 16,
                                horizontal: 16,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: const BorderSide(
                                  color: Colors.greenAccent,
                                  width: 1.5,
                                ),
                              ),
                              elevation: 6,
                            ),
                            icon: const Icon(
                              Icons.notifications_active,
                              color: Colors.amberAccent,
                              size: 26,
                            ),
                            label: const Text(
                              'اضغط هنا لتجربة صوت الأذان والتنبيه 🔔',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            onPressed: _showTestAthanDialog,
                          ),
                        ),
                        _buildGlassCard(
                          children: [
                            _buildCustomSwitch(
                              title: 'إشعار علوي منبثق',
                              subtitle: 'إظهار تنبيه بارز أعلى الشاشة عند الأذان',
                              value: settings.headsUpNotification,
                              onChanged: (val) => _updateAndSave(
                                () => settings.headsUpNotification = val,
                              ),
                            ),
                            const Divider(color: Colors.white10, height: 1),
                            _buildCustomSwitch(
                              title: 'إيقاف الأذان بأزرار الصوت',
                              subtitle:
                                  'الضغط على زر رفع أو خفض الصوت يوقف الأذان فوراً',
                              value: settings.stopWithVolumeButtons,
                              onChanged: (val) => _updateAndSave(
                                () => settings.stopWithVolumeButtons = val,
                              ),
                            ),
                            const Divider(color: Colors.white10, height: 1),
                            _buildCustomSwitch(
                              title: 'إيقاف الأذان بهزّ الهاتف',
                              subtitle: 'هزّ الهاتف برفق لكتم وإيقاف صوت الأذان',
                              value: settings.stopWithShake,
                              onChanged: (val) => _updateAndSave(
                                () => settings.stopWithShake = val,
                              ),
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
                                    Expanded(
                                      flex: 4,
                                      child: InkWell(
                                        onTap: () => _showAdjustmentInputDialog(
                                          entry.key,
                                          entry.value,
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 8,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(
                                              alpha: 0.08,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            border: Border.all(
                                              color: Colors.amberAccent
                                                  .withValues(alpha: 0.4),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              const Icon(
                                                Icons.edit,
                                                size: 14,
                                                color: Colors.amberAccent,
                                              ),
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
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(
                                            minWidth: 32,
                                            minHeight: 32,
                                          ),
                                          icon: const Icon(
                                            Icons.remove_circle_outline,
                                            color: Colors.white70,
                                            size: 22,
                                          ),
                                          onPressed: () {
                                            _updateAndSave(() {
                                              settings.prayerAdjustments[entry.key] =
                                                  entry.value - 1;
                                            });
                                          },
                                        ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(
                                            minWidth: 32,
                                            minHeight: 32,
                                          ),
                                          icon: const Icon(
                                            Icons.add_circle_outline,
                                            color: Colors.greenAccent,
                                            size: 22,
                                          ),
                                          onPressed: () {
                                            _updateAndSave(() {
                                              settings.prayerAdjustments[entry.key] =
                                                  entry.value + 1;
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

                        // 5. بطاقة شارك التطبيق كصدقة جارية
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(top: 24),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                const Color(0xFF0E3325).withValues(alpha: 0.85),
                                const Color(0xFF091426).withValues(alpha: 0.85),
                              ],
                              begin: Alignment.topRight,
                              end: Alignment.bottomLeft,
                            ),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: Colors.greenAccent.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(
                                    Icons.volunteer_activism_rounded,
                                    color: Colors.amberAccent,
                                    size: 24,
                                  ),
                                  SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'شارك التطبيق كصدقة جارية',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'الدالّ على الخير كفاعله — شارك رابط تطبيق صلاتي المجاني والخالي من الإعلانات مع أهلك وأصدقائك.',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12.5,
                                  height: 1.5,
                                ),
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF1B5E20),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.share_rounded,
                                    size: 19,
                                  ),
                                  label: const Text(
                                    'مشاركة التطبيق الآن',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  onPressed: _shareAppAsCharity,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // 6. بطاقة تحديثات التطبيق
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(top: 16),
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
                                      color: Colors.teal.withValues(
                                        alpha: 0.15,
                                      ),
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'تحديثات التطبيق',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'الإصدار المثبّت: $currentAppVersion',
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
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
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
                                          setState(
                                            () => _isCheckingUpdate = true,
                                          );
                                          await checkAppUpdate(
                                            isManual: true,
                                            context: context,
                                          );
                                          if (mounted) {
                                            setState(
                                              () => _isCheckingUpdate = false,
                                            );
                                          }
                                        },
                                ),
                              ),
                            ],
                          ),
                        ),

                        // 7. بطاقة الصدقة الجارية والتذكير
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(top: 16, bottom: 25),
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
                                'هذا التطبيق صدقة جارية عني وعن أمواتي وأموات المسلمين جميعاً.. نسألكم صالح الدعاء.',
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

class _AdjustmentInputDialog extends StatefulWidget {
  final String prayerName;
  final int initialValue;
  final ValueChanged<int> onValueChanged;

  const _AdjustmentInputDialog({
    required this.prayerName,
    required this.initialValue,
    required this.onValueChanged,
  });

  @override
  State<_AdjustmentInputDialog> createState() => _AdjustmentInputDialogState();
}

class _AdjustmentInputDialogState extends State<_AdjustmentInputDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue.toString());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _applyFromText(String rawText) {
    final parsed = int.tryParse(rawText.trim());
    if (parsed != null) {
      widget.onValueChanged(parsed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: const Color(0xFF091426),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Colors.white24),
        ),
        title: Row(
          children: [
            const Icon(
              Icons.edit_calendar,
              color: Colors.amberAccent,
              size: 26,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'معايرة وقت صلاة ${widget.prayerName}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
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
                controller: _controller,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                ),
                textAlign: TextAlign.center,
                onChanged: _applyFromText,
                onSubmitted: (val) {
                  _applyFromText(val);
                  Navigator.pop(context);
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
                  suffixStyle: const TextStyle(
                    color: Colors.white60,
                    fontSize: 14,
                  ),
                  hintText: 'مثال: 5 أو -3',
                  hintStyle: const TextStyle(
                    color: Colors.white30,
                    fontSize: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.white24),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: Colors.greenAccent,
                      width: 2,
                    ),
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
                  final label = val == 0
                      ? '0 (تصفير)'
                      : val > 0
                      ? '+$val د'
                      : '$val د';
                  return InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      _controller.text = val.toString();
                      widget.onValueChanged(val);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Text(
                        label,
                        style: const TextStyle(
                          color: Colors.amberAccent,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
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
              widget.onValueChanged(widget.initialValue);
              Navigator.pop(context);
            },
            child: const Text('إلغاء', style: TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1B5E20),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              final entered =
                  int.tryParse(_controller.text.trim()) ?? widget.initialValue;
              widget.onValueChanged(entered);
              Navigator.pop(context);
            },
            child: const Text('تم ✅'),
          ),
        ],
      ),
    );
  }
}
