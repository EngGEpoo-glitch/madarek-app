import 'package:material_ui/material_ui.dart';

import 'state_views.dart';

/// حالة الخطأ الموحّدة. العنوان ثابت وبسيط، و`message` هي التفصيلة اللي
/// الشاشة عارفاها (زي «تعذر تحميل المحاضرات») وبتظهر تحته.
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => BorhanStateView(
    emoji: '⚠️',
    title: 'حصلت مشكلة صغيرة',
    message: message,
    actionLabel: 'حاول تاني',
    onAction: onRetry,
  );
}
