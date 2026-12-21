import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/borhan_theme.dart';

/// What the owning teacher chose for one of their lectures or quizzes.
enum OwnerItemAction { open, edit, delete }

/// The long-press menu for an item the signed-in teacher owns: open, edit,
/// delete. Callers only show it to the owner — a student, or another
/// teacher, never sees it — and the Firestore rules refuse the delete for
/// anyone else regardless of what a modified client shows.
///
/// A light haptic tick marks the long press landing, the way the platform
/// menus do, so the teacher knows the press registered before the sheet
/// finishes opening.
Future<OwnerItemAction?> showOwnerItemMenu(
  BuildContext context, {
  required String title,
}) async {
  // Not awaited: the menu must open even if the platform haptic call never
  // answers (tests, devices without a vibrator).
  HapticFeedback.lightImpact();
  if (!context.mounted) return null;
  final colors = BorhanColors.of(context);
  return showModalBottomSheet<OwnerItemAction>(
    context: context,
    backgroundColor: colors.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(BorhanRadius.sheet),
      ),
    ),
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: BorhanType.cardTitle.copyWith(color: colors.ink),
            ),
            const SizedBox(height: 8),
            _MenuRow(
              key: const Key('owner-action-open'),
              icon: Icons.open_in_new_rounded,
              label: 'فتح',
              color: colors.ink,
              onTap: () => Navigator.of(context).pop(OwnerItemAction.open),
            ),
            _MenuRow(
              key: const Key('owner-action-edit'),
              icon: Icons.edit_outlined,
              label: 'تعديل',
              color: colors.ink,
              onTap: () => Navigator.of(context).pop(OwnerItemAction.edit),
            ),
            _MenuRow(
              key: const Key('owner-action-delete'),
              icon: Icons.delete_outline_rounded,
              label: 'حذف',
              color: colors.danger,
              onTap: () => Navigator.of(context).pop(OwnerItemAction.delete),
            ),
          ],
        ),
      ),
    ),
  );
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color),
      title: Text(label, style: BorhanType.body.copyWith(color: color)),
      onTap: onTap,
    );
  }
}

/// Asks the teacher to confirm a delete by name, with what it takes with it
/// spelled out. Deleting is final — there is no undo and no trash — so the
/// consequences are part of the question, not a surprise afterwards.
Future<bool> confirmOwnerDelete(
  BuildContext context, {
  required String title,
  required List<String> consequences,
}) async {
  final colors = BorhanColors.of(context);
  final scheme = Theme.of(context).colorScheme;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: colors.card,
      title: Text('حذف «$title»؟'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in consequences)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•  ', style: TextStyle(color: colors.muted)),
                  Expanded(child: Text(line)),
                ],
              ),
            ),
          const SizedBox(height: 2),
          Text(
            'الحذف نهائي ولا يمكن التراجع عنه.',
            style: TextStyle(color: colors.danger, fontWeight: FontWeight.w700),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('cancel-delete'),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('confirm-delete'),
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('حذف'),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// What deleting a lecture does, in the words the confirmation shows.
const lectureDeleteConsequences = [
  'ستختفي المحاضرة من عند الطلاب فورًا.',
  'سيُحذف تقدم الطلاب فيها ونتائج اختباراتها.',
  'ستبقى نقاط XP التي حصل عليها الطلاب كما هي.',
  'سيُعاد ترتيب المحاضرات التالية تلقائيًا.',
];

/// What deleting a quiz does, in the words the confirmation shows.
const quizDeleteConsequences = [
  'ستُحذف نتائج الطلاب في هذا الاختبار.',
  'ستبقى نقاط XP التي حصل عليها الطلاب كما هي.',
];
