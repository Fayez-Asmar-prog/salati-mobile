import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import 'notification_service.dart';

/// مفتاح عام للتحكم بالشاشات وإظهار نافذة التحديث
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// رقم الإصدار الحالي للتطبيق
const String currentAppVersion = '1.3.0';

/// رابط فحص التحديثات المباشر من واجهة الإصدارات الرسمية
const String updateCheckUrl =
    'https://api.github.com/repos/Fayez-Asmar-prog/salati-mobile/releases/latest';

/// رابط الموقع الرسمي للتحميل اليدوي والمشاركة
const String officialWebsiteUrl =
    'https://fayez-asmar-prog.github.io/apps/';

/// طلب كامل أذونات الهاتف الأساسية تلقائياً
Future<void> requestAppPermissions() async {
  try {
    await Permission.notification.request();
    await Permission.location.request();
    if (await Permission.scheduleExactAlarm.isDenied) {
      await Permission.scheduleExactAlarm.request();
    }
    if (await Permission.ignoreBatteryOptimizations.isDenied) {
      await Permission.ignoreBatteryOptimizations.request();
    }
  } catch (_) {}
}

/// مقارنة أرقام الإصدارات بدقة
bool isNewerVersion(String remote, String current) {
  try {
    final cleanRemote = remote.trim().replaceAll(RegExp(r'^[vV]'), '');
    final cleanCurrent = current.trim().replaceAll(RegExp(r'^[vV]'), '');

    final remoteParts = cleanRemote
        .split('.')
        .map(
          (e) =>
              int.tryParse(RegExp(r'\d+').firstMatch(e)?.group(0) ?? '0') ?? 0,
        )
        .toList();
    final currentParts = cleanCurrent
        .split('.')
        .map(
          (e) =>
              int.tryParse(RegExp(r'\d+').firstMatch(e)?.group(0) ?? '0') ?? 0,
        )
        .toList();

    final maxLength = remoteParts.length > currentParts.length
        ? remoteParts.length
        : currentParts.length;
    for (int i = 0; i < maxLength; i++) {
      final r = i < remoteParts.length ? remoteParts[i] : 0;
      final c = i < currentParts.length ? currentParts[i] : 0;
      if (r > c) return true;
      if (r < c) return false;
    }
    return false;
  } catch (_) {
    return false;
  }
}

/// فحص وجود تحديث جديد وعرض نافذة التحميل والتثبيت المباشر
Future<void> checkAppUpdate({
  bool isManual = false,
  BuildContext? context,
}) async {
  try {
    final response = await http.get(
      Uri.parse(updateCheckUrl),
      headers: {
        'Accept': 'application/vnd.github.v3+json',
        'User-Agent': 'Salati-App/$currentAppVersion',
      },
    ).timeout(const Duration(seconds: 10));

    if (context != null && !context.mounted) return;
    final activeContext = context ?? navigatorKey.currentContext;
    if (activeContext == null || !activeContext.mounted) return;

    if (response.statusCode == 200) {
      final data = json.decode(response.body) as Map<String, dynamic>;
      final rawTag = (data['tag_name'] ?? '').toString();
      String latestVersion = rawTag.trim().replaceAll(RegExp(r'^[vV]'), '');
      if (latestVersion.isEmpty) latestVersion = currentAppVersion;

      String downloadUrl = '';
      if (data['assets'] is List && (data['assets'] as List).isNotEmpty) {
        final assets = data['assets'] as List;
        Map<String, dynamic>? apkAsset;
        for (final item in assets) {
          if (item is Map<String, dynamic>) {
            final name = (item['name'] ?? '').toString().toLowerCase();
            if (name.endsWith('.apk')) {
              apkAsset = item;
              break;
            }
          }
        }
        final chosen = apkAsset ??
            (assets[0] is Map<String, dynamic>
                ? assets[0] as Map<String, dynamic>
                : null);
        downloadUrl = (chosen?['browser_download_url'] ?? '').toString();
      }
      if (downloadUrl.isEmpty) {
        downloadUrl = (data['html_url'] ?? officialWebsiteUrl).toString();
      }

      String changeLog = (data['body'] ?? '').toString().trim();
      if (changeLog.isEmpty) {
        changeLog = 'تحديثات وتحسينات عامة على أداء وميزات التطبيق.';
      }

      if (isNewerVersion(latestVersion, currentAppVersion)) {
        showDialog<void>(
          context: activeContext,
          barrierDismissible: false,
          builder: (ctx) => UpdateDownloadDialog(
            latestVersion: latestVersion,
            downloadUrl: downloadUrl,
            changeLog: changeLog,
          ),
        );
      } else if (isManual) {
        ScaffoldMessenger.of(activeContext).showSnackBar(
          SnackBar(
            content: Directionality(
              textDirection: TextDirection.rtl,
              child: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.greenAccent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'أنت تستخدم أحدث إصدار بالفعل (الإصدار $currentAppVersion) 🎉',
                    ),
                  ),
                ],
              ),
            ),
            backgroundColor: const Color(0xFF1B3B2B),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } else if (response.statusCode == 403) {
      if (isManual) {
        ScaffoldMessenger.of(activeContext).showSnackBar(
          SnackBar(
            content: const Directionality(
              textDirection: TextDirection.rtl,
              child: Row(
                children: [
                  Icon(Icons.hourglass_top, color: Colors.amberAccent),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'تم تجاوز حد الفحص المؤقت، يُرجى المحاولة بعد قليل.',
                      style: TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            backgroundColor: const Color(0xFF3E2D12),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } else if (isManual) {
      ScaffoldMessenger.of(activeContext).showSnackBar(
        SnackBar(
          content: const Directionality(
            textDirection: TextDirection.rtl,
            child: Row(
              children: [
                Icon(Icons.info_outline, color: Colors.orangeAccent),
                SizedBox(width: 10),
                Expanded(child: Text('لا توجد تحديثات جديدة حالياً.')),
              ],
            ),
          ),
          backgroundColor: const Color(0xFF2C2416),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  } catch (_) {
    final activeContext = (context != null && context.mounted)
        ? context
        : navigatorKey.currentContext;
    if (isManual && activeContext != null && activeContext.mounted) {
      ScaffoldMessenger.of(activeContext).showSnackBar(
        SnackBar(
          content: const Directionality(
            textDirection: TextDirection.rtl,
            child: Row(
              children: [
                Icon(Icons.wifi_off, color: Colors.redAccent),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'تعذر الاتصال بخادم التحديثات. تأكد من اتصال الإنترنت.',
                  ),
                ),
              ],
            ),
          ),
          backgroundColor: const Color(0xFF3E1A1A),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }
}

/// نافذة التحميل والتثبيت المباشر للتحديث من داخل التطبيق
class UpdateDownloadDialog extends StatefulWidget {
  final String latestVersion;
  final String downloadUrl;
  final String changeLog;

  const UpdateDownloadDialog({
    super.key,
    required this.latestVersion,
    required this.downloadUrl,
    required this.changeLog,
  });

  @override
  State<UpdateDownloadDialog> createState() => _UpdateDownloadDialogState();
}

class _UpdateDownloadDialogState extends State<UpdateDownloadDialog> {
  bool _isDownloading = false;
  bool _cancelled = false;
  bool _needsInstallPermission = false;
  double? _progress;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _downloadedFilePath;
  String? _statusMessage;
  String? _errorMessage;
  http.Client? _httpClient;

  @override
  void dispose() {
    _cancelled = true;
    try {
      _httpClient?.close();
    } catch (_) {}
    super.dispose();
  }

  String _formatMb(int bytes) {
    return (bytes / (1024 * 1024)).toStringAsFixed(1);
  }

  Future<void> _openOfficialWebsite() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final launched = await launchUrl(
        Uri.parse(officialWebsiteUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        messenger?.showSnackBar(
          const SnackBar(
            content: Directionality(
              textDirection: TextDirection.rtl,
              child: Text('تعذر فتح المتصفح تلقائياً، يُرجى فتح الموقع الرسمي يدوياً.'),
            ),
          ),
        );
      }
    } catch (_) {
      messenger?.showSnackBar(
        const SnackBar(
          content: Directionality(
            textDirection: TextDirection.rtl,
            child: Text('تعذر فتح المتصفح تلقائياً، يُرجى فتح الموقع الرسمي يدوياً.'),
          ),
        ),
      );
    }
  }

  Future<void> _triggerInstall(String filePath) async {
    setState(() {
      _errorMessage = null;
      _statusMessage = 'جارٍ فتح مثبّت التحديث...';
    });

    final result = await NotificationService().installApk(filePath);
    if (!mounted) return;

    if (result == 'STARTED') {
      setState(() {
        _needsInstallPermission = false;
        _statusMessage = 'تم فتح شاشة التثبيت. أكمل التثبيت لتحديث تطبيق صلاتي.';
      });
    } else if (result == 'NEEDS_PERMISSION') {
      setState(() {
        _needsInstallPermission = true;
        _statusMessage =
            'يُرجى تفعيل خيار «السماح من هذا المصدر» في شاشة الأمان ثم الرجوع والضغط على «تثبيت التحديث الآن».';
      });
    } else {
      setState(() {
        _errorMessage =
            'تعذر فتح مثبّت التحديث تلقائياً. يمكنك التحميل يدوياً من الموقع الرسمي أدناه.';
        _statusMessage = null;
      });
    }
  }

  Future<void> _startDirectDownload() async {
    if (_isDownloading) return;

    if (_downloadedFilePath != null && File(_downloadedFilePath!).existsSync()) {
      await _triggerInstall(_downloadedFilePath!);
      return;
    }

    if (!widget.downloadUrl.toLowerCase().contains('.apk')) {
      try {
        await launchUrl(
          Uri.parse(widget.downloadUrl),
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {
        await _openOfficialWebsite();
      }
      return;
    }

    setState(() {
      _isDownloading = true;
      _cancelled = false;
      _needsInstallPermission = false;
      _progress = null;
      _receivedBytes = 0;
      _totalBytes = 0;
      _errorMessage = null;
      _statusMessage = 'جارٍ الاتصال بخادم التحديثات...';
    });

    IOSink? sink;
    File? targetFile;
    try {
      final cacheDir = await NotificationService().getUpdateCacheDir();
      if (cacheDir == null || cacheDir.isEmpty) {
        throw Exception('تعذر تجهيز مجلد التحميل المؤقت');
      }

      final safeVersion =
          widget.latestVersion.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
      targetFile = File('$cacheDir/salati_asmar_$safeVersion.apk');
      if (await targetFile.exists()) {
        await targetFile.delete();
      }

      _httpClient = http.Client();
      final req = http.Request('GET', Uri.parse(widget.downloadUrl));
      req.headers['User-Agent'] = 'Salati-App/$currentAppVersion';
      req.headers['Accept'] = 'application/octet-stream';

      final streamedResponse =
          await _httpClient!.send(req).timeout(const Duration(seconds: 30));

      if (streamedResponse.statusCode != 200) {
        throw Exception('فشل التحميل');
      }

      final contentLength = streamedResponse.contentLength ?? 0;
      if (mounted) {
        setState(() {
          _totalBytes = contentLength;
          _statusMessage = 'جارٍ تحميل التحديث الجديد...';
        });
      }

      sink = targetFile.openWrite();
      int received = 0;
      int lastUiUpdateMs = 0;

      await for (final chunk in streamedResponse.stream) {
        if (_cancelled) break;
        sink.add(chunk);
        received += chunk.length;

        final nowMs = DateTime.now().millisecondsSinceEpoch;
        if (mounted &&
            (nowMs - lastUiUpdateMs >= 120 ||
                (contentLength > 0 && received >= contentLength))) {
          lastUiUpdateMs = nowMs;
          setState(() {
            _receivedBytes = received;
            _progress = contentLength > 0
                ? (received / contentLength).clamp(0.0, 1.0)
                : null;
          });
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      if (_cancelled) {
        if (await targetFile.exists()) {
          await targetFile.delete();
        }
        return;
      }

      final fileLen = await targetFile.length();
      if (fileLen < 500 * 1024) {
        throw Exception('الملف المحمّل غير مكتمل');
      }

      if (mounted) {
        setState(() {
          _isDownloading = false;
          _receivedBytes = fileLen;
          _totalBytes = _totalBytes > 0 ? _totalBytes : fileLen;
          _progress = 1.0;
          _downloadedFilePath = targetFile!.path;
          _statusMessage = 'اكتمل التحميل بنجاح! جارٍ فتح التثبيت...';
        });
      }

      await _triggerInstall(targetFile.path);
    } catch (_) {
      try {
        await sink?.close();
      } catch (_) {}
      try {
        if (targetFile != null && await targetFile.exists()) {
          await targetFile.delete();
        }
      } catch (_) {}
      if (mounted && !_cancelled) {
        setState(() {
          _isDownloading = false;
          _statusMessage = null;
          _errorMessage =
              'تعذر إكمال التحميل المباشر. تأكد من اتصال الإنترنت أو جرّب التحميل اليدوي من الموقع الرسمي.';
        });
      }
    } finally {
      try {
        _httpClient?.close();
      } catch (_) {}
      _httpClient = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pct = _progress != null ? (_progress! * 100).round() : null;
    final hasDownloadedReady = _downloadedFilePath != null;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: const Color(0xFF131F38),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Colors.white24),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.rocket_launch,
                color: Colors.greenAccent,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'تحديث جديد متاح 🚀',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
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
              Text(
                'يتوفر إصدار جديد (${widget.latestVersion}) لتطبيق صلاتي.\n(إصدارك الحالي: $currentAppVersion)',
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
              const SizedBox(height: 12),
              const Text(
                'الجديد في هذا التحديث:',
                style: TextStyle(
                  color: Colors.amberAccent,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                constraints: const BoxConstraints(maxHeight: 190),
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white12),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    widget.changeLog,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ),
              ),
              if (_isDownloading || _statusMessage != null) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _needsInstallPermission
                          ? Colors.amberAccent.withValues(alpha: 0.5)
                          : Colors.greenAccent.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_statusMessage != null)
                        Text(
                          _statusMessage!,
                          style: TextStyle(
                            color: _needsInstallPermission
                                ? Colors.amberAccent
                                : Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                          ),
                        ),
                      if (_isDownloading || hasDownloadedReady) ...[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: _progress,
                            minHeight: 8,
                            backgroundColor: Colors.white12,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              Colors.greenAccent,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              pct != null ? '$pct%' : 'جارٍ التحميل...',
                              style: const TextStyle(
                                color: Colors.amberAccent,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              _totalBytes > 0
                                  ? '${_formatMb(_receivedBytes)} من ${_formatMb(_totalBytes)} ميغابايت'
                                  : '${_formatMb(_receivedBytes)} ميغابايت',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (_errorMessage != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.lightBlueAccent,
                    side: BorderSide(
                      color: Colors.lightBlueAccent.withValues(alpha: 0.45),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 12,
                    ),
                  ),
                  icon: const Icon(Icons.language, size: 18),
                  label: const Text(
                    'فتح الموقع الرسمي للتحميل يدوياً',
                    style: TextStyle(fontSize: 13),
                  ),
                  onPressed: _openOfficialWebsite,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              _cancelled = true;
              try {
                _httpClient?.close();
              } catch (_) {}
              Navigator.pop(context);
            },
            child: Text(
              _isDownloading ? 'إلغاء التحميل' : 'لاحقاً',
              style: const TextStyle(color: Colors.white60),
            ),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1B5E20),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: Icon(
              hasDownloadedReady ? Icons.install_mobile : Icons.download,
              size: 18,
            ),
            label: Text(
              _isDownloading
                  ? 'جارٍ التحميل...'
                  : hasDownloadedReady
                      ? 'تثبيت التحديث الآن'
                      : _errorMessage != null
                          ? 'إعادة المحاولة'
                          : 'تحديث الآن',
            ),
            onPressed: _isDownloading ? null : _startDirectDownload,
          ),
        ],
      ),
    );
  }
}
