import 'package:material_ui/material_ui.dart';

import 'borhan_theme.dart';

/// توافق للخلف.
///
/// ده محتوى `lib/core/theme/app_theme.dart` الجديد: نفس الأسماء القديمة
/// (`AppTheme.primary` وأخواتها) عشان أي كود موجود يفضل يتحوّل (compile)
/// من غير تعديل، والقيم بقت قيم هوية برهان المعتمدة.
///
/// `AppTheme.primary` لسه `const` عشان الاستخدامات اللي جوه `const`
/// (زي خلفية شاشة البداية) متتكسرش.
abstract final class AppTheme {
  static const Color primary = Color(0xFF123A75);
  static const Color accent = Color(0xFFDFAC5C);
  static const Color background = Color(0xFFF8F7F2);
  static const Color ink = Color(0xFF16151B);

  /// A pale wash of the brand blue, for the tint behind an icon or a chip.
  static const Color primaryTint = Color(0xFFE8EEF8);

  /// The soft shadow under the brand mark on the login screen.
  static const Color primaryShadow = Color(0x33123A75);

  static ThemeData get light => BorhanTheme.light;
  static ThemeData get dark => BorhanTheme.dark;
}
