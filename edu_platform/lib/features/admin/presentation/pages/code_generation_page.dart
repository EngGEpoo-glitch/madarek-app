import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/app_message.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/borhan_theme.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/widgets/app_button.dart';
import '../../domain/models/subscription_package.dart';
import '../../domain/repositories/admin_repository.dart';
import '../../domain/models/teacher_profile.dart';
import '../providers/admin_providers.dart';

class CodeGenerationPage extends ConsumerStatefulWidget {
  const CodeGenerationPage({super.key});

  @override
  ConsumerState<CodeGenerationPage> createState() => _CodeGenerationPageState();
}

class _CodeGenerationPageState extends ConsumerState<CodeGenerationPage> {
  String? _teacherId;
  String? _packageId;
  List<String> _generatedCodes = const [];
  bool _isGenerating = false;
  final _countController = TextEditingController(text: '50');

  @override
  void dispose() {
    _countController.dispose();
    super.dispose();
  }

  int? get _count => int.tryParse(_countController.text.trim());

  @override
  Widget build(BuildContext context) {
    final teachers = ref.watch(teachersProvider);
    final packages = ref.watch(packagesProvider);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'توليد أكواد الطلاب',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 5),
                Text(
                  'حدد عدد الأكواد، وكل كود طوله 8 أحرف وصلاحية تفعيله ٧ أيام من إصداره، وبعد التفعيل الباقة بتشتغل بمدتها كاملة.',
                  style: TextStyle(color: BorhanColors.of(context).muted),
                ),
                const SizedBox(height: 18),
                teachers.when(
                  loading: () =>
                      const _InlineLoading(label: 'تحميل المدرسين...'),
                  error: (error, stackTrace) => _InlineError(
                    message: _errorMessage(error, 'تعذر تحميل المدرسين.'),
                    onRetry: () => ref.invalidate(teachersProvider),
                  ),
                  data: (items) => _TeacherSelector(
                    teachers: items,
                    selectedId: _teacherId,
                    onChanged: (value) => setState(() => _teacherId = value),
                  ),
                ),
                const SizedBox(height: 12),
                packages.when(
                  loading: () =>
                      const _InlineLoading(label: 'تحميل الباقات...'),
                  error: (error, stackTrace) => _InlineError(
                    message: _errorMessage(error, 'تعذر تحميل الباقات.'),
                    onRetry: () => ref.invalidate(packagesProvider),
                  ),
                  data: (items) => _PackageSelector(
                    packages: items,
                    selectedId: _packageId,
                    onChanged: (value) => setState(() => _packageId = value),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _countController,
                  keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'عدد الأكواد',
                    helperText:
                        'من ١ إلى ${AdminRepository.maxCodeBatch} كود في المرة الواحدة',
                    prefixIcon: Icon(Icons.confirmation_number_outlined),
                  ),
                ),
                const SizedBox(height: 16),
                AppButton.primary(
                  label: _isGenerating
                      ? 'جارٍ توليد الأكواد...'
                      : 'توليد ${_count ?? ''} كودًا',
                  icon: Icons.auto_awesome_rounded,
                  onPressed: _isGenerating ? null : _generate,
                ),
              ],
            ),
          ),
        ),
        if (_generatedCodes.isNotEmpty) ...[
          const SizedBox(height: 20),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'الأكواد الجديدة',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '${_generatedCodes.length} كود',
                style: TextStyle(color: BorhanColors.of(context).blue),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                _generatedCodes.join('\n'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  height: 1.65,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _generate() async {
    if (_teacherId == null || _packageId == null) {
      _showMessage('اختر المدرس والباقة أولًا.');
      return;
    }
    final count = _count;
    if (count == null || count < 1 || count > AdminRepository.maxCodeBatch) {
      _showMessage(
        'عدد الأكواد لازم يكون بين ١ و${AdminRepository.maxCodeBatch}.',
      );
      return;
    }

    setState(() => _isGenerating = true);
    try {
      final codes = await ref
          .read(adminRepositoryProvider)
          .generateCodes(
            teacherId: _teacherId!,
            packageId: _packageId!,
            count: count,
          );
      if (mounted) setState(() => _generatedCodes = codes);
    } on AppFailure catch (failure) {
      _showMessage(failure.message);
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  void _showMessage(String message) => showAppMessage(context, message);

  static String _errorMessage(Object error, String fallback) =>
      error is AppFailure ? error.message : fallback;
}

class _TeacherSelector extends StatelessWidget {
  const _TeacherSelector({
    required this.teachers,
    required this.selectedId,
    required this.onChanged,
  });

  final List<TeacherProfile> teachers;
  final String? selectedId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: teachers.any((teacher) => teacher.id == selectedId)
          ? selectedId
          : null,
      decoration: const InputDecoration(
        labelText: 'المدرس',
        prefixIcon: Icon(Icons.school_outlined),
      ),
      items: [
        for (final teacher in teachers)
          DropdownMenuItem(value: teacher.id, child: Text(teacher.name)),
      ],
      onChanged: teachers.isEmpty ? null : onChanged,
      hint: Text(teachers.isEmpty ? 'أضف مدرسًا أولًا' : 'اختر المدرس'),
    );
  }
}

class _PackageSelector extends StatelessWidget {
  const _PackageSelector({
    required this.packages,
    required this.selectedId,
    required this.onChanged,
  });

  final List<SubscriptionPackage> packages;
  final String? selectedId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: packages.any((item) => item.id == selectedId)
          ? selectedId
          : null,
      decoration: const InputDecoration(
        labelText: 'الباقة',
        prefixIcon: Icon(Icons.card_membership_outlined),
      ),
      items: [
        for (final package in packages)
          DropdownMenuItem(
            value: package.id,
            child: Text('${package.name} • ${package.durationDays} يوم'),
          ),
      ],
      onChanged: packages.isEmpty ? null : onChanged,
      hint: Text(packages.isEmpty ? 'أنشئ باقة أولًا' : 'اختر الباقة'),
    );
  }
}

class _InlineLoading extends StatelessWidget {
  const _InlineLoading({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Row(
      children: [
        const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: 10),
        Text(label),
      ],
    ),
  );
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          message,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
      IconButton(onPressed: onRetry, icon: const Icon(Icons.refresh_rounded)),
    ],
  );
}
