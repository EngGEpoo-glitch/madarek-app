import 'package:material_ui/material_ui.dart';

import '../theme/borhan_theme.dart';

enum AppButtonVariant { primary, secondary, danger }

/// زر التطبيق الموحّد: ارتفاعه 52 دايمًا وانحناءه 14 من الثيم.
///
/// الأساسي ذهبي، والثانوي سطح هادي، والخطر أحمر للحذف بس.
class AppButton extends StatelessWidget {
  const AppButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  }) : variant = AppButtonVariant.primary;

  const AppButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  }) : variant = AppButtonVariant.secondary;

  const AppButton.danger({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  }) : variant = AppButtonVariant.danger;

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonVariant variant;

  @override
  Widget build(BuildContext context) {
    final BorhanTokens t = BorhanColors.of(context);
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, size: 19), const SizedBox(width: 8)],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: BorhanType.button,
          ),
        ),
      ],
    );

    final Widget button = switch (variant) {
      AppButtonVariant.primary => FilledButton(
        onPressed: onPressed,
        child: child,
      ),
      AppButtonVariant.secondary => OutlinedButton(
        onPressed: onPressed,
        child: child,
      ),
      AppButtonVariant.danger => FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: t.danger,
          foregroundColor: t.brightness == Brightness.dark
              ? const Color(0xFF0A0A0E)
              : const Color(0xFFFFFFFF),
          disabledBackgroundColor: t.control,
          disabledForegroundColor: t.muted,
        ),
        child: child,
      ),
    };

    return SizedBox(
      height: BorhanTouch.button,
      width: double.infinity,
      child: button,
    );
  }
}
