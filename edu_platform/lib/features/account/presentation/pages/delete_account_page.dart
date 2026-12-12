import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/app_links.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/providers/auth_provider.dart';
import '../providers/account_providers.dart';

/// The screen Play requires: delete the account from inside the app.
///
/// Deleting is permanent, so the button stays shut until the user types the
/// word حذف with their own hand. A failed delete never looks like a success:
/// the account is still there and the reason is on screen.
class DeleteAccountPage extends ConsumerStatefulWidget {
  const DeleteAccountPage({super.key});

  @override
  ConsumerState<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends ConsumerState<DeleteAccountPage> {
  static const _confirmationWord = 'حذف';

  final _controller = TextEditingController();
  final _passwordController = TextEditingController();
  bool _deleting = false;

  @override
  void dispose() {
    _controller.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  bool get _confirmed =>
      _controller.text.trim() == _confirmationWord &&
      _passwordController.text.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('حذف الحساب')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Icon(
              Icons.warning_amber_rounded,
              size: 44,
              color: theme.colorScheme.error,
            ),
            const SizedBox(height: 12),
            const Text(
              'حذف حسابك نهائي: لن تستطيع الدخول به، ولن يصل أحد إلى بياناتك بعده.',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 16),
            const Text('لن يكون بالإمكان الوصول إلى:'),
            const SizedBox(height: 8),
            const _LossRow('اسمك وبيانات حسابك'),
            const _LossRow('نقاطك ودرجاتك'),
            const _LossRow('تقدمك في المحاضرات'),
            const _LossRow('سجل خروجك من الامتحانات'),
            const SizedBox(height: 20),
            Text(
              'لو تفضل الحذف من المتصفح بدلًا من التطبيق، افتح صفحة حذف الحساب:',
              style: theme.textTheme.bodySmall,
            ),
            TextButton.icon(
              onPressed: () => ref
                  .read(urlLauncherProvider)
                  .call(Uri.parse(AppLinks.deleteAccountWebUrl)),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('صفحة حذف الحساب على الويب'),
            ),
            const SizedBox(height: 12),
            Text(
              'اكتب كلمة «$_confirmationWord» للمتابعة:',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              textDirection: TextDirection.rtl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: _confirmationWord,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'كلمة المرور',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _passwordController,
              obscureText: true,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'كلمة المرور التي تدخل بها',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'نطلبها لأن الحذف لازم يتأكد إنك صاحب الحساب. مش بتتخزن ولا بتتبعت '
              'لحد، ولو غلطت مش بيتحذف أي حاجة.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              onPressed: _confirmed && !_deleting ? _confirmAndDelete : null,
              child: _deleting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('حذف حسابي نهائيًا'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmAndDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('هل أنت متأكد؟'),
        content: const Text('سيُحذف حسابك وكل بياناتك الآن ولا يمكن استرجاعها.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('نعم، احذف حسابي'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    try {
      await ref
          .read(accountDeletionRepositoryProvider)
          .deleteOwnAccount(password: _passwordController.text);
      await ref.read(authControllerProvider.notifier).logout();
      if (!mounted) return;
      context.go('/login');
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(failure.message)));
    } catch (_) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر حذف الحساب. حاول مرة أخرى.')),
      );
    }
  }
}

class _LossRow extends StatelessWidget {
  const _LossRow(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            Icons.close_rounded,
            size: 18,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
