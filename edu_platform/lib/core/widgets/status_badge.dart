import 'package:material_ui/material_ui.dart';

import '../theme/borhan_theme.dart';

/// حالة الشارة. كل حالة ليها لونها المعتمد في الوضعين.
enum BorhanStatus { success, warning, danger, locked, info, gold }

extension BorhanStatusColor on BorhanStatus {
  Color color(BorhanTokens t) => switch (this) {
    BorhanStatus.success => t.success,
    BorhanStatus.warning => t.warning,
    BorhanStatus.danger => t.danger,
    BorhanStatus.locked => t.locked,
    BorhanStatus.info => t.blue,
    BorhanStatus.gold => t.goldDeep,
  };
}

/// شارة حالة دائرية: خلفية خفيفة من لون الحالة ونص بنفس اللون.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    this.status = BorhanStatus.info,
    this.icon,
  });

  final String label;
  final BorhanStatus status;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final BorhanTokens t = BorhanColors.of(context);
    final Color color = status.color(t);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(BorhanRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
          ] else ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: BorhanType.chip.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// شريحة فلتر دائرية، لمسها 44 على الأقل.
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final BorhanTokens t = BorhanColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? t.blueSoft : t.inset,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? t.blue : t.hairline),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Container(
            constraints: const BoxConstraints(minHeight: BorhanTouch.filter),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            child: Text(
              label,
              style: BorhanType.bodySmall.copyWith(
                color: selected ? t.blue : t.muted,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
