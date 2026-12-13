import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_message.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../domain/models/subscription_package.dart';
import '../providers/admin_providers.dart';

class PackagesManagementPage extends ConsumerWidget {
  const PackagesManagementPage({super.key});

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
        padding: const EdgeInsets.all(16),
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
            for (final package in items) _PackageCard(package: package),
        ],
      ),
    );
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({required this.package});

  final SubscriptionPackage package;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: const CircleAvatar(
          backgroundColor: Color(0xFFFFF3DF),
          child: Icon(
            Icons.workspace_premium_outlined,
            color: Color(0xFFE49828),
          ),
        ),
        title: Text(
          package.name,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${package.codeCount} كود • ${package.durationDays} يوم',
        ),
        trailing: Text(
          '${package.price.toStringAsFixed(0)} ج.م',
          style: const TextStyle(
            color: AppTheme.primary,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _PackageFormDialog extends ConsumerStatefulWidget {
  const _PackageFormDialog();

  @override
  ConsumerState<_PackageFormDialog> createState() => _PackageFormDialogState();
}

class _PackageFormDialogState extends ConsumerState<_PackageFormDialog> {
  final _nameController = TextEditingController();
  final _codeCountController = TextEditingController(text: '50');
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
