import 'package:material_ui/material_ui.dart';

import '../theme/borhan_theme.dart';
import 'app_button.dart';
import 'borhan_entry.dart';

/// شكل الحالة الموحّد: رمز كبير، عنوان واضح، شرح بسيط، وزر ذهبي لو فيه
/// خطوة جاية. كل الحالات (فراغ/خطأ/لا نت/نجاح) بتتبني عليه.
class BorhanStateView extends StatelessWidget {
  const BorhanStateView({
    super.key,
    required this.emoji,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final String emoji;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final BorhanTokens t = BorhanColors.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(BorhanSpace.cardPadding),
        child: BorhanEntry(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                excludeSemantics: true,
                child: Text(emoji, style: const TextStyle(fontSize: 44)),
              ),
              const SizedBox(height: BorhanSpace.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: BorhanType.screenTitle.copyWith(color: t.ink),
              ),
              if (message != null) ...[
                const SizedBox(height: BorhanSpace.sm),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: BorhanType.bodySmall.copyWith(color: t.muted),
                ),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: BorhanSpace.lg),
                AppButton.primary(label: actionLabel!, onPressed: onAction),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// مفيش محتوى لسه.
class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    this.title = 'لسه مفيش محاضرات هنا',
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => BorhanStateView(
    emoji: '📭',
    title: title,
    message: message,
    actionLabel: actionLabel,
    onAction: onAction,
  );
}

/// النت مقطوع خالص (غير شريط ضعف النت اللي بيظهر والمحتوى موجود).
class OfflineStateView extends StatelessWidget {
  const OfflineStateView({
    super.key,
    this.message = 'اتأكد من النت وحاول تاني.',
    this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => BorhanStateView(
    emoji: '📴',
    title: 'مفيش نت دلوقتي',
    message: message,
    actionLabel: onRetry == null ? null : 'حاول تاني',
    onAction: onRetry,
  );
}

/// العملية خلصت على خير.
class SuccessStateView extends StatelessWidget {
  const SuccessStateView({
    super.key,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => BorhanStateView(
    emoji: '🎉',
    title: title,
    message: message,
    actionLabel: actionLabel,
    onAction: onAction,
  );
}
