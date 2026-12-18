/// Arabic date and time labels shared by every screen.
///
/// The digits and the slashes between them are direction-neutral, so the
/// labels are built as plain strings the way the whole app already writes
/// dates.
library;

/// "05/12/2026، 10:30", or "تاريخ غير معروف" when there is no date.
///
/// The date and the time are separated by a comma, not by the word "الساعة",
/// and the pair is wrapped in left-to-right embedding marks: without them the
/// bidi algorithm runs the two numbers together and the reader sees the time
/// before the date.
String formatDateTimeAr(DateTime? date) {
  if (date == null) return 'تاريخ غير معروف';
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  // U+202A .. U+202C: draw this run left to right, whatever surrounds it.
  return '\u202A$day/$month/${date.year}، $hour:$minute\u202C';
}

/// "05/12/2026", or "تاريخ غير معروف" when there is no date.
String formatDateAr(DateTime? date) {
  if (date == null) return 'تاريخ غير معروف';
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day/$month/${date.year}';
}
