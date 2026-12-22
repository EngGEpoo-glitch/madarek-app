import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/borhan_theme.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_message.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../data/repositories/firestore_limited_admins_repository.dart';
import '../../domain/models/limited_admin.dart';
import '../providers/admin_providers.dart';

/// The owner's limited-admin desk: create an admin by name and login
/// code, suspend one, restore one. Only the owner reaches this screen,
/// and the rules refuse creating or un-suspending an admin to everyone
/// else, including a limited admin themselves.
class LimitedAdminsPage extends ConsumerWidget {
  const LimitedAdminsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final admins = ref.watch(limitedAdminsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('الأدمن المحدودون')),
      body: admins.when(
        loading: () => const LoadingView(),
        error: (error, stackTrace) => ErrorView(
          message: error is AppFailure
              ? error.message
              : 'تعذر تحميل الأدمن المحدودين.',
          onRetry: () => ref.invalidate(limitedAdminsProvider),
        ),
        data: (items) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            AppButton.primary(
              label: 'إضافة أدمن محدود',
              icon: Icons.admin_panel_settings_outlined,
              onPressed: () => _openCreateForm(context, ref),
            ),
            const SizedBox(height: 8),
            Text(
              'الأدمن المحدود بيضيف وبيأرشف مدرسين، وبيعمل باقات وباقات أكواد كاملة، وبيجدد بالكود بس. مش بيشوف بيانات طلاب، ومش بيضيف كود مفرد، ومش بيعمل أدمن تاني.',
              style: TextStyle(
                color: BorhanColors.of(context).muted,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 14),
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 38),
                child: Column(
                  children: [
                    Icon(Icons.admin_panel_settings_outlined, size: 40),
                    SizedBox(height: 10),
                    Text('لا يوجد أدمن محدودون بعد'),
                  ],
                ),
              )
            else
              for (final admin in items)
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: AppTheme.primaryTint,
                      child: Text(
                        admin.name.isEmpty ? 'أ' : admin.name.characters.first,
                        style: const TextStyle(
                          color: AppTheme.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            admin.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: BorhanColors.of(context).inset,
                            borderRadius: BorderRadius.circular(
                              BorhanRadius.pill,
                            ),
                          ),
                          child: Text(
                            admin.isActive ? 'نشط' : 'موقوف',
                            style: BorhanType.caption.copyWith(
                              color: BorhanColors.of(context).muted,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    subtitle: Text(
                      admin.isActive
                          ? 'يدخل بكوده من خانة كود الطالب'
                          : 'كوده مش شغال لحد ما تسترجعه',
                    ),
                    trailing: IconButton(
                      key: Key(
                        admin.isActive
                            ? 'suspend-admin-${admin.id}'
                            : 'restore-admin-${admin.id}',
                      ),
                      tooltip: admin.isActive
                          ? 'إيقاف الأدمن'
                          : 'استرجاع الأدمن',
                      onPressed: () => _confirmSuspend(context, ref, admin),
                      icon: Icon(
                        admin.isActive
                            ? Icons.pause_circle_outline_rounded
                            : Icons.play_circle_outline_rounded,
                        color: admin.isActive
                            ? BorhanColors.of(context).muted
                            : BorhanColors.of(context).blue,
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCreateForm(BuildContext context, WidgetRef ref) async {
    final created = await showDialog<bool>(
      context: context,
      builder: (context) => const _LimitedAdminFormDialog(),
    );
    if (created == true) ref.invalidate(limitedAdminsProvider);
  }

  /// Suspending deletes nothing: the account and its code stay, the code
  /// simply stops working until the owner restores it.
  Future<void> _confirmSuspend(
    BuildContext context,
    WidgetRef ref,
    LimitedAdminProfile admin,
  ) async {
    final suspending = admin.isActive;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          suspending ? 'إيقاف «${admin.name}»؟' : 'استرجاع «${admin.name}»؟',
        ),
        content: Text(
          suspending
              ? 'كود دخوله هيقف فورًا ومش هيقدر يعمل أي حاجة، بس حسابه وشغله اللي فات هيفضلوا موجودين، وتقدر تسترجعه في أي وقت بنفس الكود.'
              : 'الأدمن هيرجع نشط، وكوده القديم هيشتغل تاني زي ما كان.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const Key('confirm-suspend-admin'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(suspending ? 'أوقف الأدمن' : 'استرجع الأدمن'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref
          .read(limitedAdminsRepositoryProvider)
          .setLimitedAdminSuspended(adminId: admin.id, suspended: suspending);
      ref.invalidate(limitedAdminsProvider);
      if (context.mounted) {
        showAppMessage(
          context,
          suspending ? 'اتوقف الأدمن وكوده وقف.' : 'رجع الأدمن نشط وكوده شغال.',
        );
      }
    } on AppFailure catch (failure) {
      if (context.mounted) showAppMessage(context, failure.message);
    }
  }
}

class _LimitedAdminFormDialog extends ConsumerStatefulWidget {
  const _LimitedAdminFormDialog();

  @override
  ConsumerState<_LimitedAdminFormDialog> createState() =>
      _LimitedAdminFormDialogState();
}

class _LimitedAdminFormDialogState
    extends ConsumerState<_LimitedAdminFormDialog> {
  final _nameController = TextEditingController();
  final _codeController = TextEditingController(
    text: generateLimitedAdminCode(),
  );
  bool _isSaving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('إضافة أدمن محدود'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const Key('limited-admin-name'),
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'اسم الأدمن'),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('limited-admin-code'),
                controller: _codeController,
                textCapitalization: TextCapitalization.characters,
                textDirection: TextDirection.ltr,
                maxLength: 8,
                decoration: InputDecoration(
                  labelText: 'كود الدخول',
                  helperText: '8 حروف وأرقام. ده كلمة سر الحساب، اديه للأدمن بس، ويدخل بيه من خانة كود الطالب.',
                  suffixIcon: IconButton(
                    tooltip: 'توليد كود جديد',
                    onPressed: () => setState(
                      () => _codeController.text = generateLimitedAdminCode(),
                    ),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('save-limited-admin'),
          onPressed: _isSaving ? null : _save,
          child: Text(_isSaving ? 'جارٍ الإنشاء...' : 'اعمل الأدمن'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    try {
      await ref
          .read(limitedAdminsRepositoryProvider)
          .createLimitedAdmin(
            name: _nameController.text,
            code: _codeController.text,
          );
      if (mounted) Navigator.pop(context, true);
    } on AppFailure catch (failure) {
      if (mounted) showAppMessage(context, failure.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}
