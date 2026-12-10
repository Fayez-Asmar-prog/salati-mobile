import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../services/notification_service.dart';

/// تجهيز نص المشاركة الصافي والمرتب بدون أي روابط أو عبارات ترويجية
String buildCleanShareText({
  required String bodyText,
  String? reflection,
  String? reference,
}) {
  final buffer = StringBuffer()..write(bodyText.trim());
  if (reflection != null && reflection.trim().isNotEmpty) {
    buffer
      ..writeln()
      ..writeln()
      ..write(reflection.trim());
  }
  if (reference != null && reference.trim().isNotEmpty) {
    buffer
      ..writeln()
      ..write('— ${reference.trim()}');
  }
  return buffer.toString();
}

class _ShareCardTheme {
  final String name;
  final List<Color> gradient;
  final Color accent;
  final Color border;

  const _ShareCardTheme({
    required this.name,
    required this.gradient,
    required this.accent,
    required this.border,
  });
}

const List<_ShareCardTheme> _kCardThemes = [
  _ShareCardTheme(
    name: 'زمردي داكن',
    gradient: [Color(0xFF06211B), Color(0xFF0B3B2E), Color(0xFF041712)],
    accent: Color(0xFFFFD54F),
    border: Color(0xFF4CAF50),
  ),
  _ShareCardTheme(
    name: 'كحلي ملكي ذهبي',
    gradient: [Color(0xFF07152B), Color(0xFF102A4C), Color(0xFF040D1B)],
    accent: Color(0xFFFFD54F),
    border: Color(0xFFFFCA28),
  ),
  _ShareCardTheme(
    name: 'ليلي هادئ',
    gradient: [Color(0xFF141326), Color(0xFF231F3E), Color(0xFF0B0A18)],
    accent: Color(0xFFE1BEE7),
    border: Color(0xFF9575CD),
  ),
];

/// فتح ورقة مشاركة الذكر أو بطاقة اليوم كصورة فاخرة أو كنص نقي
Future<void> showShareCardSheet(
  BuildContext context, {
  required String title,
  required String bodyText,
  String? reflection,
  String? reference,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF091426),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _ShareCardSheetContent(
      title: title,
      bodyText: bodyText,
      reflection: reflection,
      reference: reference,
    ),
  );
}

class _ShareCardSheetContent extends StatefulWidget {
  final String title;
  final String bodyText;
  final String? reflection;
  final String? reference;

  const _ShareCardSheetContent({
    required this.title,
    required this.bodyText,
    this.reflection,
    this.reference,
  });

  @override
  State<_ShareCardSheetContent> createState() => _ShareCardSheetContentState();
}

class _ShareCardSheetContentState extends State<_ShareCardSheetContent> {
  final GlobalKey _repaintKey = GlobalKey();
  int _selectedThemeIdx = 0;
  bool _isSharingImage = false;

  Future<void> _shareAsText() async {
    final cleanText = buildCleanShareText(
      bodyText: widget.bodyText,
      reflection: widget.reflection,
      reference: widget.reference,
    );
    await SharePlus.instance.share(ShareParams(text: cleanText));
  }

  Future<void> _shareAsImage() async {
    if (_isSharingImage) return;
    setState(() => _isSharingImage = true);

    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final boundary =
          _repaintKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) {
        throw Exception('تعذر تجهيز البطاقة');
      }

      final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData == null) {
        throw Exception('تعذر تحويل البطاقة إلى صورة');
      }

      final pngBytes = byteData.buffer.asUint8List();
      final shareDir = await NotificationService().getShareCacheDir();
      final directoryPath =
          (shareDir != null && shareDir.isNotEmpty)
              ? shareDir
              : Directory.systemTemp.path;
      final filePath =
          '$directoryPath/salati_card_${DateTime.now().millisecondsSinceEpoch}.png';
      final file = File(filePath);
      await file.writeAsBytes(pngBytes, flush: true);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
        ),
      );
    } catch (_) {
      messenger?.showSnackBar(
        const SnackBar(
          content: Directionality(
            textDirection: TextDirection.rtl,
            child: Text('تعذر إنشاء الصورة حالياً، يمكنك المشاركة كنص.'),
          ),
          backgroundColor: Color(0xFF3E1A1A),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSharingImage = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = _kCardThemes[_selectedThemeIdx];
    final hasReflection =
        widget.reflection != null && widget.reflection!.trim().isNotEmpty;
    final hasReference =
        widget.reference != null && widget.reference!.trim().isNotEmpty;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(height: 14),
              const Row(
                children: [
                  Icon(Icons.auto_awesome, color: Colors.amberAccent, size: 22),
                  SizedBox(width: 8),
                  Text(
                    'معاينة ومشاركة البطاقة',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // البطاقة الفاخرة النقية القابلة للالتقاط بدقة عالية (3x)
              RepaintBoundary(
                key: _repaintKey,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(22, 24, 22, 16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: theme.gradient,
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: theme.border.withValues(alpha: 0.55),
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: theme.accent.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          '🕌 ${widget.title}',
                          style: TextStyle(
                            color: theme.accent,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        widget.bodyText,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          height: 1.85,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (hasReflection) ...[
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: theme.accent.withValues(alpha: 0.2),
                            ),
                          ),
                          child: Text(
                            widget.reflection!.trim(),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                              height: 1.55,
                            ),
                          ),
                        ),
                      ],
                      if (hasReference) ...[
                        const SizedBox(height: 12),
                        Text(
                          widget.reference!.trim(),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: theme.accent.withValues(alpha: 0.88),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      // توقيع زاوي هادئ وراقٍ باسم التطبيق فقط بدون أي روابط
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.nights_stay_rounded,
                              size: 13,
                              color: theme.accent.withValues(alpha: 0.55),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'صلاتي',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.55),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),
              // اختيار ثيم البطاقة
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_kCardThemes.length, (i) {
                  final t = _kCardThemes[i];
                  final selected = i == _selectedThemeIdx;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: ChoiceChip(
                      selected: selected,
                      selectedColor: t.gradient[1],
                      backgroundColor: Colors.white.withValues(alpha: 0.06),
                      side: BorderSide(
                        color: selected ? t.accent : Colors.white24,
                        width: selected ? 1.5 : 1,
                      ),
                      label: Text(
                        t.name,
                        style: TextStyle(
                          color: selected ? Colors.white : Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onSelected: (_) {
                        setState(() => _selectedThemeIdx = i);
                      },
                    ),
                  );
                }),
              ),

              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1B5E20),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: _isSharingImage
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.image_outlined, size: 20),
                      label: Text(
                        _isSharingImage ? 'جارٍ التجهيز...' : 'مشاركة كصورة',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: _isSharingImage ? null : _shareAsImage,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.amberAccent,
                        side: const BorderSide(color: Colors.amberAccent),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.text_snippet_outlined, size: 20),
                      label: const Text(
                        'مشاركة كنص',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: _shareAsText,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
