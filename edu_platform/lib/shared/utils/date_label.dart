/// Arabic date and time labels shared by every screen.
///
/// The digits and the slashes between them are direction-neutral, so the
/// labels are built as plain strings the way the whole app already writes
/// dates.
library;

/// "05/12/2026، 10:30", or "تاريخ غير معروف" when there is no date.
///
/// The date and the time are separated by a comma, not by the word "الساعة":
/// with an Arabic word between two numbers, the bidi algorithm puts the time
/// first and the reader sees "10:30 الساعة 05/12/2026".
String formatDateTimeAr(DateTime? date) {
  if (date == null) return 'تاريخ غير معروف';
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '$day/$month/${date.year}، $hour:$minute';
}

/// "05/12/2026", or "تاريخ غير معروف" when there is no date.
String formatDateAr(DateTime? date) {
  if (date == null) return 'تاريخ غير معروف';
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day/$month/${date.year}';
}
