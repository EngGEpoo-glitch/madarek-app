import 'package:material_ui/material_ui.dart';

import '../../../../shared/models/parent_report.dart';

/// Approved light-board palette for the teacher screens, kept local to the
/// teacher feature so the shared theme stays untouched by this change.
///
/// Light: surface #FFF, inset #F1EFE8, ink #16151B, blue #123A75,
/// gold #DFAC5C, success #0E7C4A, warning #B45309, danger #B42318,
/// locked #74727F. Dark: surface #1D1D26, inset #101015, ink #F5F3F0,
/// blue #8FB0F5, gold #E5B166, success #5FD3A0, warning #F5B04C,
/// danger #F08A80, locked #9E9CA9.
class TeacherPalette {
  const TeacherPalette({
    required this.surface,
    required this.inset,
    required this.ink,
    required this.blue,
    required this.gold,
    required this.success,
    required this.warning,
    required this.danger,
    required this.locked,
  });

  final Color surface;
  final Color inset;
  final Color ink;
  final Color blue;
  final Color gold;
  final Color success;
  final Color warning;
  final Color danger;
  final Color locked;

  static const light = TeacherPalette(
    surface: Color(0xFFFFFFFF),
    inset: Color(0xFFF1EFE8),
    ink: Color(0xFF16151B),
    blue: Color(0xFF123A75),
    gold: Color(0xFFDFAC5C),
    success: Color(0xFF0E7C4A),
    warning: Color(0xFFB45309),
    danger: Color(0xFFB42318),
    locked: Color(0xFF74727F),
  );

  static const dark = TeacherPalette(
    surface: Color(0xFF1D1D26),
    inset: Color(0xFF101015),
    ink: Color(0xFFF5F3F0),
    blue: Color(0xFF8FB0F5),
    gold: Color(0xFFE5B166),
    success: Color(0xFF5FD3A0),
    warning: Color(0xFFF5B04C),
    danger: Color(0xFFF08A80),
    locked: Color(0xFF9E9CA9),
  );

  static TeacherPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;

  /// Hairline that works on [surface] in both modes.
  Color get hairline => ink.withValues(alpha: 0.09);
}

/// Type scale for the light board: 22 / 16 / 14 / 12.
abstract final class TeacherType {
  static const title = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w900,
    height: 1.25,
  );
  static const name = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w800,
    height: 1.35,
  );
  static const body = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.45,
  );
  static const small = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );
}

/// Weak-connection strip. There is no shared offline widget in the app yet,
/// so this is a small local one: the caller decides when it is visible
/// (today: when one of the dashboard's data providers failed to load).
class TeacherOfflineBanner extends StatelessWidget {
  const TeacherOfflineBanner({super.key, required this.visible});

  final bool visible;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final palette = TeacherPalette.of(context);
    return Container(
      key: const Key('teacher-offline-banner'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: palette.warning.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.wifi_off_rounded, size: 20, color: palette.warning),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'النت ضعيف — التعديلات هتتحفظ وتتبعت أول ما النت يرجع',
              style: TeacherType.body.copyWith(color: palette.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// The student-list filters from the approved preview.
enum TeacherStudentFilter {
  all('الكل'),
  active('✅ نشط'),
  expiring('⏰ كوده قرب يخلص'),
  archived('🗄️ مؤرشف');

  const TeacherStudentFilter(this.label);

  final String label;
}

/// Whether [student] matches the search [query] and [filter].
///
/// Honest limits of the data the teacher list actually carries today:
/// [ParentReportStudent] has no activation code and no subscription end, so
/// the search matches the name (and grade) only, and the "code about to
/// expire" filter matches nobody until the shared model/repository expose
/// `activationCode` / `subscriptionEndsAt`. Nothing is guessed here.
bool teacherStudentMatches(
  ParentReportStudent student, {
  required String query,
  required TeacherStudentFilter filter,
}) {
  final matchesFilter = switch (filter) {
    TeacherStudentFilter.all => true,
    TeacherStudentFilter.active => !student.isArchived,
    // No expiry date reaches this list yet; see the doc comment above.
    TeacherStudentFilter.expiring => false,
    TeacherStudentFilter.archived => student.isArchived,
  };
  if (!matchesFilter) return false;
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return true;
  return student.name.toLowerCase().contains(needle) ||
      '${student.grade}'.contains(needle);
}

/// Search field plus filter chips, shared by the dashboard preview list and
/// the full students page.
class TeacherStudentSearchAndFilters extends StatelessWidget {
  const TeacherStudentSearchAndFilters({
    super.key,
    required this.controller,
    required this.filter,
    required this.onQueryChanged,
    required this.onFilterChanged,
  });

  final TextEditingController controller;
  final TeacherStudentFilter filter;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<TeacherStudentFilter> onFilterChanged;

  @override
  Widget build(BuildContext context) {
    final palette = TeacherPalette.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('teacher-student-search'),
          controller: controller,
          onChanged: onQueryChanged,
          decoration: InputDecoration(
            hintText: 'دوّر باسم الطالب أو الكود…',
            prefixIcon: Icon(Icons.search_rounded, color: palette.locked),
            filled: true,
            fillColor: palette.inset,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: palette.hairline),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: palette.blue, width: 1.5),
            ),
          ),
          style: TeacherType.body.copyWith(color: palette.ink),
        ),
        const SizedBox(height: 12),
        // Bounded height: a horizontal viewport inside a vertical list
        // otherwise gets unlimited height and fails to lay out.
        SizedBox(
          height: 42,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in TeacherStudentFilter.values) ...[
                  _FilterChip(
                    key: Key('teacher-student-filter-${item.name}'),
                    label: item.label,
                    selected: item == filter,
                    onTap: () => onFilterChanged(item),
                  ),
                  if (item != TeacherStudentFilter.values.last)
                    const SizedBox(width: 12),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TeacherPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: selected
          ? (isDark ? palette.blue.withValues(alpha: 0.22) : palette.blue)
          : palette.inset,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(
            label,
            style: TeacherType.body.copyWith(
              color: selected
                  ? (isDark ? palette.blue : Colors.white)
                  : palette.ink,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

/// One student row: 46dp round avatar with the first letter, name, a
/// grade/code-binding line, a status badge, and the 48x48 soft-red delete
/// (archive, for a student) button when [onDelete] is given.
class TeacherStudentRow extends StatelessWidget {
  const TeacherStudentRow({
    super.key,
    required this.student,
    this.onTap,
    this.onDelete,
    this.deleting = false,
  });

  final ParentReportStudent student;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  final bool deleting;

  String get _initial {
    final name = student.name.trim();
    if (name.isEmpty) return '؟';
    return String.fromCharCode(name.runes.first);
  }

  @override
  Widget build(BuildContext context) {
    final palette = TeacherPalette.of(context);
    final archived = student.isArchived;
    final badgeColor = archived ? palette.locked : palette.success;
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: palette.hairline),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 23,
                backgroundColor: archived
                    ? palette.inset
                    : palette.blue.withValues(alpha: 0.14),
                child: Text(
                  _initial,
                  style: TeacherType.name.copyWith(
                    color: archived ? palette.locked : palette.blue,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TeacherType.name.copyWith(color: palette.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      archived
                          ? 'الصف ${student.grade} • مؤرشف'
                          : 'الصف ${student.grade} • '
                                '${student.deviceBound ? 'الكود مربوط' : 'الكود لسه ما اتربطش'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TeacherType.small.copyWith(color: palette.locked),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  archived ? 'مؤرشف' : 'نشط',
                  style: TeacherType.small.copyWith(
                    color: badgeColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (onDelete != null) ...[
                const SizedBox(width: 12),
                Semantics(
                  button: true,
                  label: 'حذف ${student.name}',
                  child: Material(
                    color: palette.danger.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      key: Key('archive-student-${student.id}'),
                      onTap: deleting ? null : onDelete,
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: deleting
                            ? const Padding(
                                padding: EdgeInsets.all(14),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                Icons.delete_outline_rounded,
                                color: palette.danger,
                                size: 24,
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Empty search/filter result, exactly as approved.
class TeacherNoStudentMatch extends StatelessWidget {
  const TeacherNoStudentMatch({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = TeacherPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Text(
        '🔍 مفيش طالب مطابق للبحث ده',
        textAlign: TextAlign.center,
        style: TeacherType.body.copyWith(color: palette.locked),
      ),
    );
  }
}

/// The unified confirmation bottom sheet: title, one honest body line,
/// optional consequence lines, cancel / confirm.
Future<bool> showTeacherConfirmSheet(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  Key? confirmKey,
  List<String> extraLines = const [],
  bool danger = true,
}) async {
  final palette = TeacherPalette.of(context);
  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: palette.surface,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) {
      final colors = TeacherPalette.of(sheetContext);
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: TeacherType.title.copyWith(color: colors.ink)),
              const SizedBox(height: 12),
              Text(body, style: TeacherType.body.copyWith(color: colors.ink)),
              for (final line in extraLines) ...[
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '•  ',
                      style: TeacherType.body.copyWith(color: colors.locked),
                    ),
                    Expanded(
                      child: Text(
                        line,
                        style: TeacherType.body.copyWith(color: colors.locked),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('cancel-delete'),
                      onPressed: () => Navigator.of(sheetContext).pop(false),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(64, 52),
                        foregroundColor: colors.ink,
                        backgroundColor: colors.inset,
                        side: BorderSide(color: colors.hairline),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text('إلغاء', style: TeacherType.name),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      key: confirmKey ?? const Key('confirm-delete'),
                      onPressed: () => Navigator.of(sheetContext).pop(true),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(64, 52),
                        backgroundColor: danger ? colors.danger : colors.blue,
                        foregroundColor:
                            Theme.of(sheetContext).brightness == Brightness.dark
                            ? const Color(0xFF16151B)
                            : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(confirmLabel, style: TeacherType.name),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
  return confirmed == true;
}

/// Unified delete confirmation for something that really is deleted for
/// good (a lecture): the approved wording, verbatim.
Future<bool> showTeacherDeleteSheet(
  BuildContext context, {
  required String target,
  List<String> consequences = const [],
}) => showTeacherConfirmSheet(
  context,
  title: 'متأكد إنك عايز تحذف؟',
  body: 'هتحذف $target نهائيًا، ومش هتقدر ترجّعه بعد كده',
  confirmLabel: 'أيوه احذف',
  extraLines: consequences,
);

/// A teacher never deletes a student: the record is archived and can be
/// restored. The sheet keeps the unified shape but says that plainly
/// instead of promising a permanent delete that does not happen.
Future<bool> showTeacherArchiveStudentSheet(
  BuildContext context, {
  required String studentName,
}) => showTeacherConfirmSheet(
  context,
  title: 'أرشفة الطالب',
  body:
      'هتشيل $studentName من قائمتك بالأرشفة. شغله وبياناته محفوظين، '
      'مفيش حاجة بتتمسح، وتقدر ترجّعه بعد كده.',
  confirmLabel: 'أيوه أرشف',
  confirmKey: const Key('confirm-archive-student'),
);
