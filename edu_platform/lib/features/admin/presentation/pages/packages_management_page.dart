import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/borhan_theme.dart';
import '../../../../core/widgets/app_message.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../domain/models/subscription_package.dart';
import '../providers/admin_providers.dart';

class PackagesManagementPage extends ConsumerWidget {
  const PackagesManagementPage({super.key, this.limited = false});

  /// A limited admin creates packages but never deletes one; the rules
  /// refuse the delete, so the button is not offered.
  final bool limited;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final packages = ref.watch(packagesProvider);
    return packages.when(
      loading: () => const LoadingView(),
      error: (error, stackTrace) => ErrorView(
        message: error is AppFailure ? error.message : 'تعذر تحميل الباقات.',
        onRetry: () => ref.invalidate(packagesProvider),
      ),
      data: (items) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          AppButton.primary(
            label: 'إنشاء باقة جديدة',
            icon: Icons.add_card_rounded,
            onPressed: () async {
              final created = await showDialog<bool>(
                context: context,
                builder: (context) => const _PackageFormDialog(),
              );
              if (created == true) ref.invalidate(packagesProvider);
            },
          ),
          const SizedBox(height: 14),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 38),
              child: Column(
                children: [
                  Icon(Icons.card_membership_outlined, size: 40),
                  SizedBox(height: 10),
                  Text('لا توجد باقات بعد'),
                  SizedBox(height: 4),
                  Text('أنشئ باقة لتبدأ إصدار أكواد الاشتراك.'),
                ],
              ),
            )
          else
            for (final package in items)
              _PackageCard(package: package, ref: ref, limited: limited),
        ],
      ),
    );
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({
    required this.package,
    required this.ref,
    this.limited = false,
  });

  final SubscriptionPackage package;
  final WidgetRef ref;
  final bool limited;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: colors.inset,
          child: Icon(Icons.workspace_premium_outlined, color: colors.gold),
        ),
        title: Text(
          package.name,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${package.codeCount} كود • ${package.durationDays} يوم',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${package.price.toStringAsFixed(0)} ج.م',
              style: TextStyle(color: colors.blue, fontWeight: FontWeight.w800),
            ),
            if (!limited)
              IconButton(
                key: Key('delete-package-${package.id}'),
                tooltip: 'مسح الباقة',
                icon: Icon(Icons.delete_outline_rounded, color: colors.danger),
                onPressed: () => _confirmDelete(context),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('مسح باقة «${package.name}»؟'),
        content: const Text(
          'الباقة هتتمسح ومش هتقدر تولّد أكواد جديدة منها. الأكواد اللي اتولدت منها قبل كده هتفضل شغالة عادي لحد ما تخلص مدتها.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const Key('confirm-delete-package'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('امسح الباقة'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(adminRepositoryProvider).deletePackage(package.id);
      ref.invalidate(packagesProvider);
      if (context.mounted) showAppMessage(context, 'اتمسحت الباقة.');
    } on AppFailure catch (failure) {
      if (context.mounted) showAppMessage(context, failure.message);
    }
  }
}

class _PackageFormDialog extends ConsumerStatefulWidget {
  const _PackageFormDialog();

  @override
  ConsumerState<_PackageFormDialog> createState() => _PackageFormDialogState();
}

class _PackageFormDialogState extends ConsumerState<_PackageFormDialog> {
  final _nameController = TextEditingController();
  final _codeCountController = TextEditingController();
  final _durationController = TextEditingController(text: '30');
  final _priceController = TextEditingController();
  bool _isSaving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _codeCountController.dispose();
    _durationController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('إنشاء باقة'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'اسم الباقة'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _codeCountController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'عدد الأكواد'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _durationController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'مدة الصلاحية بالأيام',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _priceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'السعر بالجنيه'),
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
          onPressed: _isSaving ? null : _save,
          child: Text(_isSaving ? 'جارٍ الحفظ...' : 'حفظ الباقة'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    final codeCount = int.tryParse(_codeCountController.text.trim());
    final duration = int.tryParse(_durationController.text.trim());
    final price = double.tryParse(_priceController.text.trim());
    if (name.isEmpty ||
        codeCount == null ||
        codeCount < 1 ||
        duration == null ||
        duration < 1 ||
        price == null ||
        price < 0) {
      _showMessage('راجع بيانات الباقة وتأكد من إدخال أرقام صحيحة.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      await ref
          .read(adminRepositoryProvider)
          .createPackage(
            name: name,
            codeCount: codeCount,
            durationDays: duration,
            price: price,
          );
      if (mounted) Navigator.pop(context, true);
    } on AppFailure catch (failure) {
      _showMessage(failure.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showMessage(String message) => showAppMessage(context, message);
}
