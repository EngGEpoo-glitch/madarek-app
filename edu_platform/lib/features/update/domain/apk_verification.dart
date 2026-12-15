/// Whether a downloaded file may be handed to the installer.
///
/// The check is deliberately separate from the download: it is the part that
/// can be wrong in a way nobody notices until an install fails on a phone, so
/// it is a pure function with its own tests.
///
/// Returns the reason the file must not be installed, in the words the student
/// sees, or null when the file is whole.
String? verifyDownload({
  required int actualSize,
  required String actualSha256,
  int? expectedSize,
  String? expectedSha256,
}) {
  if (actualSize <= 0) {
    return 'الملف اللي اتحمّل فاضي. جرّب تحمّل التحديث تاني.';
  }
  if (expectedSize != null && actualSize != expectedSize) {
    return 'الملف ناقص: اتحمّل $actualSize بايت بدل $expectedSize. جرّب تاني.';
  }
  final expected = expectedSha256?.toLowerCase();
  if (expected != null && actualSha256.toLowerCase() != expected) {
    return 'الملف وصل تالف. اتمسح، جرّب تحمّله تاني.';
  }
  return null;
}
