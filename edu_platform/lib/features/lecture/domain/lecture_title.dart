/// Why a lecture title cannot be saved, or null when it can.
///
/// The rules hold the same bounds (a non-empty string of at most 200), so this
/// is the answer the teacher reads before the write rather than a permission
/// error after it.
String? lectureTitleRefusal(String? title) {
  final clean = (title ?? '').trim();
  if (clean.isEmpty) return 'عنوان المحاضرة مينفعش يبقى فاضي.';
  if (clean.length > 200) return 'عنوان المحاضرة أطول من ٢٠٠ حرف.';
  return null;
}
