import 'package:material_ui/material_ui.dart';

import '../theme/borhan_theme.dart';
import 'app_text_field.dart';

/// A password field with a show/hide eye.
///
/// Engineers who looked at the app could not read back what they typed into
/// the password box, and every screen that asks for a password had the same
/// gap. The toggle belongs to the field, so no screen has to re-implement it:
/// one control, the same labels and the same announcement everywhere.
///
/// The field itself is a plain [TextField], so `find.byType(TextField)` in the
/// tests keeps working and callers keep their own controller, key and
/// callbacks.
class AppPasswordField extends StatefulWidget {
  const AppPasswordField({
    super.key,
    required this.controller,
    this.labelText,
    this.helperText,
    this.errorText,
    this.prefixIcon,
    this.textInputAction,
    this.textDirection,
    this.onChanged,
    this.onSubmitted,
    this.fieldKey,
    this.autofillHints,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String? labelText;
  final String? helperText;

  /// رسالة خطأ بلغة بسيطة بتظهر تحت الخانة، زي باقي الخانات.
  final String? errorText;
  final IconData? prefixIcon;
  final TextInputAction? textInputAction;
  final TextDirection? textDirection;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Key placed on the inner field, so a test can target this one box.
  final Key? fieldKey;
  final Iterable<String>? autofillHints;
  final bool enabled;

  @override
  State<AppPasswordField> createState() => _AppPasswordFieldState();
}

class _AppPasswordFieldState extends State<AppPasswordField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    final BorhanTokens t = BorhanColors.of(context);
    final bool hasError =
        widget.errorText != null && widget.errorText!.isNotEmpty;
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(BorhanRadius.field),
          borderSide: BorderSide(color: color, width: width),
          gapPadding: 6,
        );
    final Widget field = TextField(
      key: widget.fieldKey,
      controller: widget.controller,
      obscureText: !_visible,
      enabled: widget.enabled,
      textDirection: widget.textDirection,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      decoration: InputDecoration(
        labelText: widget.labelText,
        helperText: hasError ? null : widget.helperText,
        enabledBorder: hasError ? border(t.danger) : null,
        focusedBorder: hasError ? border(t.danger, 1.5) : null,
        prefixIcon: widget.prefixIcon == null ? null : Icon(widget.prefixIcon),
        suffixIcon: IconButton(
          // The eye says what tapping it will do, not what the field is now,
          // and screen readers hear the same words.
          icon: Icon(
            _visible
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
          ),
          tooltip: _visible ? 'إخفاء كلمة المرور' : 'إظهار كلمة المرور',
          onPressed: () => setState(() => _visible = !_visible),
        ),
      ),
    );
    if (!hasError) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        field,
        FieldErrorText(message: widget.errorText!),
      ],
    );
  }
}
