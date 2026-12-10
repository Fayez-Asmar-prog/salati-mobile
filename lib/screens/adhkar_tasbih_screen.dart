import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/adhkar_data.dart';
import '../services/notification_service.dart';
import '../widgets/share_card_sheet.dart';

/// شاشة الأذكار الموثّقة (الصباح والمساء) والمسبحة الإلكترونية الذكية بزر خفض الصوت
class AdhkarTasbihScreen extends StatefulWidget {
  final bool isVisible;

  const AdhkarTasbihScreen({
    super.key,
    required this.isVisible,
  });

  @override
  State<AdhkarTasbihScreen> createState() => _AdhkarTasbihScreenState();
}

class _AdhkarTasbihScreenState extends State<AdhkarTasbihScreen>
    with WidgetsBindingObserver {
  // 0 = أذكار الصباح، 1 = أذكار المساء، 2 = المسبحة
  late int _activeSubTab;

  // تقدم الأذكار اليومي: {dhikrId: count}
  Map<String, int> _adhkarProgress = {};

  // بيانات المسبحة
  String _selectedTasbihId = kTasbihPresets.first.id;
  Map<String, int> _tasbihTodayCounts = {};
  int _tasbihTotalAllTime = 0;

  String get _todayKey {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  bool get _shouldCaptureVolumeDown => widget.isVisible && _activeSubTab == 2;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _activeSubTab = DateTime.now().hour >= 15 ? 1 : 0;
    _loadAllProgress();
    _syncVolumeCapture();
  }

  @override
  void didUpdateWidget(covariant AdhkarTasbihScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isVisible != widget.isVisible) {
      _syncVolumeCapture();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncVolumeCapture();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      unawaited(NotificationService().setTasbihVolumeCapture(false));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationService().setVolumeTasbihCallback(null);
    unawaited(NotificationService().setTasbihVolumeCapture(false));
    super.dispose();
  }

  void _syncVolumeCapture() {
    final active = _shouldCaptureVolumeDown;
    NotificationService().setVolumeTasbihCallback(
      active ? _incrementActiveTasbih : null,
    );
    unawaited(NotificationService().setTasbihVolumeCapture(active));
  }

  Future<void> _loadAllProgress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedDay = prefs.getString('salati_adhkar_day') ?? '';

      Map<String, int> loadedAdhkar = {};
      Map<String, int> loadedTasbihToday = {};

      if (savedDay == _todayKey) {
        final rawAdhkar = prefs.getString('salati_adhkar_counts');
        if (rawAdhkar != null && rawAdhkar.isNotEmpty) {
          final m = jsonDecode(rawAdhkar) as Map<String, dynamic>;
          m.forEach((k, v) => loadedAdhkar[k] = (v as num).toInt());
        }
        final rawTasbih = prefs.getString('salati_tasbih_today_counts');
        if (rawTasbih != null && rawTasbih.isNotEmpty) {
          final m = jsonDecode(rawTasbih) as Map<String, dynamic>;
          m.forEach((k, v) => loadedTasbihToday[k] = (v as num).toInt());
        }
      }

      final totalAll = prefs.getInt('salati_tasbih_total_all') ?? 0;
      final savedPreset =
          prefs.getString('salati_tasbih_selected') ?? kTasbihPresets.first.id;

      if (mounted) {
        setState(() {
          _adhkarProgress = loadedAdhkar;
          _tasbihTodayCounts = loadedTasbihToday;
          _tasbihTotalAllTime = totalAll;
          _selectedTasbihId =
              kTasbihPresets.any((p) => p.id == savedPreset)
                  ? savedPreset
                  : kTasbihPresets.first.id;
        });
      }
    } catch (_) {}
  }

  Future<void> _persistProgress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('salati_adhkar_day', _todayKey);
      await prefs.setString('salati_adhkar_counts', jsonEncode(_adhkarProgress));
      await prefs.setString(
        'salati_tasbih_today_counts',
        jsonEncode(_tasbihTodayCounts),
      );
      await prefs.setInt('salati_tasbih_total_all', _tasbihTotalAllTime);
      await prefs.setString('salati_tasbih_selected', _selectedTasbihId);
    } catch (_) {}
  }

  void _tapDhikr(DhikrItem item) {
    final current = _adhkarProgress[item.id] ?? 0;
    if (current >= item.repeat) return;

    final next = current + 1;
    if (next == item.repeat) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.selectionClick();
    }

    setState(() {
      _adhkarProgress[item.id] = next;
    });
    unawaited(_persistProgress());
  }

  void _resetAdhkarList(List<DhikrItem> list) {
    setState(() {
      for (final item in list) {
        _adhkarProgress.remove(item.id);
      }
    });
    unawaited(_persistProgress());
  }

  void _incrementActiveTasbih() {
    if (!mounted) return;
    final preset = kTasbihPresets.firstWhere(
      (p) => p.id == _selectedTasbihId,
      orElse: () => kTasbihPresets.first,
    );
    final nextToday = (_tasbihTodayCounts[preset.id] ?? 0) + 1;

    if (nextToday % preset.defaultTarget == 0) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }

    setState(() {
      _tasbihTodayCounts[preset.id] = nextToday;
      _tasbihTotalAllTime++;
    });
    unawaited(_persistProgress());
  }

  void _resetCurrentTasbihToday() {
    setState(() {
      _tasbihTodayCounts[_selectedTasbihId] = 0;
    });
    unawaited(_persistProgress());
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // شريط التبديل الداخلي: أذكار الصباح | أذكار المساء | المسبحة
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFF0A172B).withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Row(
              children: [
                _buildSubTabButton(0, 'أذكار الصباح', Icons.wb_sunny_outlined),
                _buildSubTabButton(1, 'أذكار المساء', Icons.nights_stay_outlined),
                _buildSubTabButton(2, 'المسبحة', Icons.touch_app_outlined),
              ],
            ),
          ),
        ),
        Expanded(
          child: _activeSubTab == 2
              ? _buildTasbihView()
              : _buildAdhkarListView(
                  _activeSubTab == 0 ? kMorningAdhkar : kEveningAdhkar,
                  _activeSubTab == 0 ? 'أذكار الصباح' : 'أذكار المساء',
                ),
        ),
      ],
    );
  }

  Widget _buildSubTabButton(int index, String label, IconData icon) {
    final selected = _activeSubTab == index;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          setState(() => _activeSubTab = index);
          _syncVolumeCapture();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFF1B5E20).withValues(alpha: 0.9)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: selected
                ? Border.all(color: Colors.greenAccent.withValues(alpha: 0.5))
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.amberAccent : Colors.white60,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? Colors.white : Colors.white70,
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAdhkarListView(List<DhikrItem> items, String sectionLabel) {
    final completedCount = items
        .where((it) => (_adhkarProgress[it.id] ?? 0) >= it.repeat)
        .length;
    final ratio = items.isEmpty ? 0.0 : completedCount / items.length;

    return Column(
      children: [
        // شريط التقدم + زر إعادة الضبط اليومي
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF0A172B).withValues(alpha: 0.75),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Text(
                      'أُنجز $completedCount من ${items.length} ذكراً',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.amberAccent,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 30),
                      ),
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text(
                        'إعادة ضبط',
                        style: TextStyle(fontSize: 12),
                      ),
                      onPressed: () => _resetAdhkarList(items),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 6,
                    backgroundColor: Colors.white12,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Colors.greenAccent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final count = _adhkarProgress[item.id] ?? 0;
              final done = count >= item.repeat;

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: done
                      ? const Color(0xFF0D2E20).withValues(alpha: 0.75)
                      : const Color(0xFF0A172B).withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: done
                        ? Colors.greenAccent.withValues(alpha: 0.55)
                        : Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _tapDhikr(item),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.title,
                                  style: TextStyle(
                                    color: done
                                        ? Colors.greenAccent
                                        : Colors.amberAccent,
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'مشاركة الذكر',
                                icon: const Icon(
                                  Icons.share_rounded,
                                  color: Colors.white70,
                                  size: 19,
                                ),
                                onPressed: () {
                                  showShareCardSheet(
                                    context,
                                    title: '$sectionLabel • ${item.title}',
                                    bodyText: item.text,
                                    reflection: item.virtue,
                                    reference: item.source,
                                  );
                                },
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: done
                                      ? const Color(0xFF1B5E20)
                                      : Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: done
                                        ? Colors.greenAccent
                                        : Colors.amberAccent.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (done) ...[
                                      const Icon(
                                        Icons.check_circle,
                                        color: Colors.greenAccent,
                                        size: 15,
                                      ),
                                      const SizedBox(width: 4),
                                    ],
                                    Text(
                                      '$count / ${item.repeat}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            item.text,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              height: 1.85,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            item.virtue,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.source,
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildTasbihView() {
    final activePreset = kTasbihPresets.firstWhere(
      (p) => p.id == _selectedTasbihId,
      orElse: () => kTasbihPresets.first,
    );
    final todayCount = _tasbihTodayCounts[activePreset.id] ?? 0;
    final cycleCount = todayCount % activePreset.defaultTarget;
    final progressValue =
        (todayCount > 0 && cycleCount == 0)
            ? 1.0
            : (cycleCount / activePreset.defaultTarget).clamp(0.0, 1.0);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: Column(
        children: [
          // اختيار الذكر
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: kTasbihPresets.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final p = kTasbihPresets[index];
                final selected = p.id == _selectedTasbihId;
                return ChoiceChip(
                  selected: selected,
                  selectedColor: const Color(0xFF1B5E20),
                  backgroundColor: const Color(0xFF0A172B).withValues(alpha: 0.8),
                  side: BorderSide(
                    color: selected ? Colors.greenAccent : Colors.white24,
                  ),
                  label: Text(
                    p.text,
                    style: TextStyle(
                      color: selected ? Colors.white : Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onSelected: (_) {
                    setState(() => _selectedTasbihId = p.id);
                    unawaited(_persistProgress());
                  },
                );
              },
            ),
          ),

          const SizedBox(height: 16),

          // بطاقة الذكر النشط
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: BoxDecoration(
              color: const Color(0xFF0A172B).withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: Colors.amberAccent.withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              children: [
                Text(
                  activePreset.text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.amberAccent,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  activePreset.subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // زر التسبيح الدائري الكبير
          GestureDetector(
            onTap: _incrementActiveTasbih,
            child: SizedBox(
              width: 220,
              height: 220,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 220,
                    height: 220,
                    child: CircularProgressIndicator(
                      value: progressValue,
                      strokeWidth: 9,
                      backgroundColor: Colors.white12,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        Colors.greenAccent,
                      ),
                    ),
                  ),
                  Container(
                    width: 192,
                    height: 192,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const RadialGradient(
                        colors: [Color(0xFF14394E), Color(0xFF081729)],
                      ),
                      border: Border.all(
                        color: Colors.amberAccent.withValues(alpha: 0.45),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.greenAccent.withValues(alpha: 0.16),
                          blurRadius: 18,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$todayCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 48,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'الدورة: $cycleCount / ${activePreset.defaultTarget}',
                          style: const TextStyle(
                            color: Colors.amberAccent,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'اضغط هنا للتسبيح',
                          style: TextStyle(color: Colors.white60, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),

          // تلميح زر خفض الصوت
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.volume_down_rounded, color: Colors.greenAccent, size: 20),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'يمكنك التسبيح أيضاً بالضغط على زر خفض الصوت أثناء وجودك هنا',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // إحصائيات المسبحة + أزرار التحكم
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0A172B).withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'إجمالي التسبيحات',
                        style: TextStyle(color: Colors.white60, fontSize: 11),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$_tasbihTotalAllTime',
                        style: const TextStyle(
                          color: Colors.amberAccent,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.amberAccent,
                          side: const BorderSide(color: Colors.white24),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.restart_alt, size: 18),
                        label: const Text(
                          'تصفير عدّاد اليوم',
                          style: TextStyle(fontSize: 12),
                        ),
                        onPressed: _resetCurrentTasbihToday,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1B5E20),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.share_rounded, size: 17),
                        label: const Text(
                          'مشاركة الذكر',
                          style: TextStyle(fontSize: 12),
                        ),
                        onPressed: () {
                          showShareCardSheet(
                            context,
                            title: 'ذكر الله',
                            bodyText: activePreset.text,
                            reference: activePreset.subtitle,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
