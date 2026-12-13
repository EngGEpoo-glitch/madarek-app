import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/theme/borhan_theme.dart';

import '../../data/update_source.dart';
import '../providers/update_providers.dart';

/// "الإصدار 1.0.0 (4)", so he and the team can tell which build a phone runs.
class VersionLabel extends ConsumerWidget {
  const VersionLabel({super.key, this.style});

  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final installed = ref.watch(installedBuildProvider).asData?.value;
    if (installed == null) return const SizedBox.shrink();
    return Text(
      'الإصدار ${installed.label}',
      textAlign: TextAlign.center,
      style: style ?? TextStyle(color: BorhanColors.of(context).muted, fontSize: 12),
    );
  }
}

/// Tells the user a newer build exists and opens the download. Draws nothing
/// when the app is current or the check could not run.
class UpdateBanner extends ConsumerWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final latest = ref.watch(availableUpdateProvider).asData?.value;
    if (latest == null) return const SizedBox.shrink();
    return Card(
      key: const Key('update-banner'),
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      color: const Color(0xFFFFF4D6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Icon(Icons.system_update_rounded),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'يوجد إصدار أحدث من برهان (${latest.version}). حدّث التطبيق للحصول على آخر التحسينات.',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () => launchUrl(
                Uri.parse(latestApkUrl),
                mode: LaunchMode.externalApplication,
              ),
              child: const Text('تحديث'),
            ),
          ],
        ),
      ),
    );
  }
}
