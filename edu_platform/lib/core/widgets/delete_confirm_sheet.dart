import 'package:material_ui/material_ui.dart';

import '../theme/borhan_theme.dart';
import 'app_button.dart';

/// تأكيد الحذف الموحّد في التطبيق كله: Bottom Sheet بانحناء 26، سؤال
/// واضح، وشرح إن الحذف نهائي. بيرجع `true` لو المستخدم أكّد الحذف،
/// و`false` أو `null` لو لغى أو قفل الشيت.
///
/// [target] هو اسم الحاجة اللي هتتحذف زي ما المستخدم شايفها، مثال:
/// `showBorhanDeleteConfirm(context, target: 'محاضرة الفيزياء')`.
Future<bool?> showBorhanDeleteConfirm(
  BuildContext context, {
  required String target,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(BorhanRadius.sheet),
      ),
    ),
    builder: (sheetContext) => BorhanDeleteConfirmSheet(
      target: target,
      onCancel: () => Navigator.of(sheetContext).pop(false),
      onConfirm: () => Navigator.of(sheetContext).pop(true),
    ),
  );
}

/// محتوى شيت تأكيد الحذف، لوحده عشان يتعرض ويتختبر من غير تنقّل.
class BorhanDeleteConfirmSheet extends StatelessWidget {
  const BorhanDeleteConfirmSheet({
    super.key,
    required this.target,
    required this.onCancel,
    required this.onConfirm,
  });

  final String target;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final BorhanTokens t = BorhanColors.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          BorhanSpace.cardPadding,
          BorhanSpace.sm,
          BorhanSpace.cardPadding,
          BorhanSpace.cardPadding,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'متأكد إنك عايز تحذف؟',
              style: BorhanType.screenTitle.copyWith(color: t.ink),
            ),
            const SizedBox(height: BorhanSpace.sm),
            Text(
              'هتحذف $target نهائيًا، ومش هتقدر ترجّعه بعد كده',
              style: BorhanType.bodySmall.copyWith(color: t.muted),
            ),
            const SizedBox(height: BorhanSpace.lg),
            Row(
              children: [
                Expanded(
                  child: AppButton.secondary(
                    label: 'إلغاء',
                    onPressed: onCancel,
                  ),
                ),
                const SizedBox(width: BorhanSpace.cardGap),
                Expanded(
                  child: AppButton.danger(
                    label: 'أيوه احذف',
                    onPressed: onConfirm,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
