import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../data/apk_downloader.dart';
import '../data/update_memory.dart';
import '../data/update_installer.dart';
import '../domain/apk_signer.dart';
import '../domain/app_update.dart';
import 'providers/update_providers.dart';

/// The prompt: what the newer build is, one line about it, and the choice.
/// Nothing downloads until the student taps "حدّث الآن".
Future<void> showUpdatePrompt(
  BuildContext context, {
  required LatestBuild latest,
}) async {
  final now = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('update-prompt'),
      title: const Text('فيه تحديث جديد لبرهان'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('الإصدار ${latest.version} (${latest.build})'),
          if (latest.notes != null) ...[
            const SizedBox(height: 8),
            Text(latest.notes!),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('لاحقًا'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('حدّث الآن'),
        ),
      ],
    ),
  );
  if (now == true && context.mounted) {
    await startUpdate(context, latest: latest);
  }
}

/// Downloads the APK and hands it to the system installer.
///
/// The download is the app's own, into the app's cache, and the install is the
/// student's tap on Android's own screen: nothing here installs by itself.
Future<void> startUpdate(
  BuildContext context, {
  required LatestBuild latest,
}) async {
  final installer = const ApkInstaller();
  if (!await installer.canInstall()) {
    if (!context.mounted) return;
    final open = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('update-permission'),
        title: const Text('محتاج إذن التثبيت'),
        content: const Text(
          'أندرويد مش بيسمح لتطبيق إنه يثبّت تطبيق تاني غير لما تسمح له. '
          'افتح الإعدادات، فعّل «السماح من هذا المصدر»، وارجع جرّب تاني.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('بعدين'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('افتح الإعدادات'),
          ),
        ],
      ),
    );
    if (open == true) await installer.openInstallPermissionSettings();
    return;
  }
  if (!context.mounted) return;
  final apkUrl = latest.apkUrl;
  if (apkUrl == null) {
    // The manifest can be ahead of the release it points at: it is a file on
    // main, the APK is an asset of a release he has not published yet. Say so
    // plainly instead of starting a download that cannot finish.
    await _message(
      context,
      'التحديث لسه مش متاح',
      'فيه إصدار أحدث (${latest.version})، بس ملف التحديث لسه ما اتنشرش. '
      'جرّب تاني بعدين، أو كلّم مدرسك.',
    );
    return;
  }
  final outcome = await showDialog<_DownloadOutcome>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _DownloadDialog(latest: latest),
  );
  if (!context.mounted || outcome == null) return;
  if (outcome.error != null) {
    await _message(context, 'التحديث مكملش', outcome.error!);
    return;
  }
  // Android answers "app not installed" only after the student has waited
  // through the install screen, and the reason - a different signing key - is
  // never in that dialog. The file's own certificate can be read before then,
  // so the one case that needs a different action is named here instead.
  final refusal = signerRefusal(
    buildCertSha256: buildCertSha256,
    apkCertSha256: await apkSignerSha256(outcome.download!.file),
  );
  if (refusal != null) {
    await UpdateMemory.markSignatureRefused();
    if (context.mounted) await _message(context, 'محتاج تثبيت من جديد', refusal);
    return;
  }
  try {
    await installer.install(outcome.download!.file.path);
    await UpdateMemory.clearSignatureRefused();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'كمّل التثبيت من الشاشة اللي فتحت. لو رفضت، هنعرض عليك التحديث تاني المرة الجاية.',
          ),
        ),
      );
    }
  } on ApkInstallException catch (error) {
    if (context.mounted) await _message(context, 'التثبيت مفتحش', error.message);
  }
}

/// The manual check behind the account menu.
Future<void> checkForUpdates(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final installed = await ref.read(installedBuildProvider.future);
  if (!context.mounted) return;
  final latest = await ref.read(updateSourceProvider).latestBuild();
  // The check reached the release source, so this copy is current enough to
  // talk to it: whatever refusal was remembered belongs to a copy that is gone.
  if (latest != null) await UpdateMemory.clearSignatureRefused();
  if (!context.mounted) return;
  switch (decideUpdateCheck(installed: installed, latest: latest)) {
    case UpdateCheckOutcome.unreachable:
      // A failed check says it failed. It never claims the app is current.
      messenger?.showSnackBar(
        const SnackBar(
          content: Text(
            'مش قادر أتحقق من التحديثات. اتأكد من الإنترنت وحاول تاني.',
          ),
        ),
      );
    case UpdateCheckOutcome.current:
      messenger?.showSnackBar(
        SnackBar(content: Text('إنت على آخر إصدار (${installed!.label}).')),
      );
    case UpdateCheckOutcome.newer:
      await showUpdatePrompt(context, latest: latest!);
  }
}

Future<void> _message(BuildContext context, String title, String body) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('حسنًا'),
          ),
        ],
      ),
    );

class _DownloadOutcome {
  const _DownloadOutcome({this.download, this.error});

  final ApkDownload? download;
  final String? error;
}

/// The download itself, with progress, and nothing else: it pops with the file
/// or with the reason there is no file.
class _DownloadDialog extends StatefulWidget {
  const _DownloadDialog({required this.latest});

  final LatestBuild latest;

  @override
  State<_DownloadDialog> createState() => _DownloadDialogState();
}

class _DownloadDialogState extends State<_DownloadDialog> {
  double _progress = 0;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      final cache = await getTemporaryDirectory();
      final download = await const ApkDownloader().download(
        url: Uri.parse(widget.latest.apkUrl!),
        cacheDirectory: cache,
        expectedSize: widget.latest.sizeBytes,
        expectedSha256: widget.latest.sha256,
        onProgress: (value) {
          if (mounted) setState(() => _progress = value);
        },
      );
      _close(_DownloadOutcome(download: download));
    } on ApkDownloadException catch (error) {
      _close(_DownloadOutcome(error: error.message));
    } catch (error) {
      _close(
        const _DownloadOutcome(
          error: 'حصلت مشكلة وإحنا بنحمّل التحديث. جرّب تاني.',
        ),
      );
    }
  }

  void _close(_DownloadOutcome outcome) {
    if (_closed || !mounted) return;
    _closed = true;
    Navigator.of(context).pop(outcome);
  }

  @override
  Widget build(BuildContext context) {
    final percent = (_progress * 100).round();
    return AlertDialog(
      key: const Key('update-progress'),
      title: const Text('بنحمّل التحديث'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinearProgressIndicator(value: _progress == 0 ? null : _progress),
          const SizedBox(height: 12),
          Text('$percent%'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => _close(const _DownloadOutcome(error: 'اتقفل التحميل.')),
          child: const Text('إلغاء'),
        ),
      ],
    );
  }
}

/// Kept so the flow has one place that knows where the cache is; the dialog
/// uses it and a test can point it somewhere harmless.
Future<Directory> updateCacheDirectory() => getTemporaryDirectory();
