/// Arabic labels and small formatters shared by the grading screens.
library;

/// "05/12/2026 الساعة 10:30" — a plain date and time with no neutral
/// punctuation, which an Arabic paragraph would otherwise reorder.
String formatGradingDate(DateTime? date) {
  if (date == null) return 'تاريخ غير معروف';
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '$day/$month/${date.year} الساعة $hour:$minute';
}

/// "1 درجة واحدة", "2 درجتان", "3 درجات" ... "11 درجة".
String pointsLabel(int points) {
  if (points == 1) return 'درجة واحدة';
  if (points == 2) return 'درجتان';
  if (points <= 10) return '$points درجات';
  return '$points درجة';
}
