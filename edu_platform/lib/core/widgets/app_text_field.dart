import 'package:material_ui/material_ui.dart';

import '../theme/borhan_theme.dart';

/// رسالة الخطأ اللي بتظهر تحت أي خانة، بلغة بسيطة ولون الخطر.
/// بتستخدمها الخانة العادية وخانة كلمة المرور عشان الشكل يبقى واحد.
class FieldErrorText extends StatelessWidget {
  const FieldErrorText({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final BorhanTokens t = BorhanColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6, right: 4, left: 4),
      child: Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline_rounded, size: 16, color: t.danger),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                message,
                style: BorhanType.secondary.copyWith(color: t.danger),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// خانة إدخال موحّدة: ارتفاعها 54، ورسالة خطأها تحتها على طول.
///
/// الشاشة هي اللي بتكتب رسالة الخطأ بلغة بسيطة (مثال: «الكود ده مش
/// موجود، راجعه وحاول تاني») وتحطها في [errorText].
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    this.labelText,
    this.hintText,
    this.helperText,
    this.errorText,
    this.prefixIcon,
    this.suffixIcon,
    this.keyboardType,
    this.textInputAction,
    this.textDirection,
    this.onChanged,
    this.onSubmitted,
    this.fieldKey,
    this.autofillHints,
    this.enabled = true,
    this.obscureText = false,
    this.maxLines = 1,
  });

  final TextEditingController controller;
  final String? labelText;
  final String? hintText;
  final String? helperText;
  final String? errorText;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextDirection? textDirection;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Key placed on the inner field, so a test can target this one box.
  final Key? fieldKey;
  final Iterable<String>? autofillHints;
  final bool enabled;
  final bool obscureText;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final BorhanTokens t = BorhanColors.of(context);
    final bool hasError = errorText != null && errorText!.isNotEmpty;
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(BorhanRadius.field),
          borderSide: BorderSide(color: color, width: width),
          gapPadding: 6,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: fieldKey,
          controller: controller,
          enabled: enabled,
          obscureText: obscureText,
          maxLines: obscureText ? 1 : maxLines,
          keyboardType: keyboardType,
          textDirection: textDirection,
          textInputAction: textInputAction,
          autofillHints: autofillHints,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          decoration: InputDecoration(
            labelText: labelText,
            hintText: hintText,
            helperText: hasError ? null : helperText,
            prefixIcon: prefixIcon == null ? null : Icon(prefixIcon),
            suffixIcon: suffixIcon,
            // الحدود الحمرا من هنا، والرسالة نفسها تحت الخانة برّه
            // الـ InputDecoration عشان تبقى بنفس شكل كل الخانات.
            enabledBorder: hasError ? border(t.danger) : null,
            focusedBorder: hasError ? border(t.danger, 1.5) : null,
          ),
        ),
        if (hasError) FieldErrorText(message: errorText!),
      ],
    );
  }
}
