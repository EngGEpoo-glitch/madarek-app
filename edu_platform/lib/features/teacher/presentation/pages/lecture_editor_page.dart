import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/lecture_content_provider.dart';
import '../../../../core/providers/lecture_provider.dart';
import '../../../../core/widgets/app_button.dart';

class LectureEditorPage extends ConsumerStatefulWidget {
  const LectureEditorPage({super.key});

  @override
  ConsumerState<LectureEditorPage> createState() => _LectureEditorPageState();
}

class _LectureEditorPageState extends ConsumerState<LectureEditorPage> {
  final _titleController = TextEditingController();
  int? _selectedGrade;
  bool _isSaving = false;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final grades = ref.watch(teacherAllowedGradesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('محاضرة جديدة')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'بيانات المحاضرة',
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: _titleController,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'عنوان المحاضرة',
                          prefixIcon: Icon(Icons.menu_book_rounded),
                        ),
                      ),
                      const SizedBox(height: 14),
                      grades.when(
                        loading: () => const LinearProgressIndicator(),
                        error: (error, stackTrace) => Text(
                          error is AppFailure
                              ? error.message
                              : 'تعذر تحميل صفوفك المسموحة.',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                        data: (items) => items.isEmpty
                            ? const Text(
                                'لا توجد صفوف مسموحة لحسابك. تواصل مع الإدارة.',
                              )
                            : DropdownButtonFormField<int>(
                                initialValue: items.contains(_selectedGrade)
                                    ? _selectedGrade
                                    : null,
                                decoration: const InputDecoration(
                                  labelText: 'الصف الدراسي',
                                  prefixIcon: Icon(Icons.school_outlined),
                                ),
                                items: [
                                  for (final grade in items)
                                    DropdownMenuItem(
                                      value: grade,
                                      child: Text('الصف $grade'),
                                    ),
                                ],
                                onChanged: (value) =>
                                    setState(() => _selectedGrade = value),
                              ),
                      ),
                      const SizedBox(height: 20),
                      AppButton.primary(
                        label: _isSaving ? 'جارٍ الحفظ...' : 'إنشاء المحاضرة',
                        icon: Icons.check_circle_outline_rounded,
                        onPressed: _isSaving ? null : () => _save(grades),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _save(AsyncValue<List<int>> grades) async {
    final title = _titleController.text.trim();
    final availableGrades = grades.value ?? const <int>[];
    final grade = _selectedGrade;
    if (title.isEmpty || grade == null || !availableGrades.contains(grade)) {
      _showMessage('أدخل عنوان المحاضرة واختر صفًا مسموحًا.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      final lecture = await ref
          .read(lectureContentRepositoryProvider)
          .createLecture(title: title, grade: grade);
      ref.invalidate(lecturesProvider);
      if (mounted) context.go('/lectures/${lecture.id}');
    } on AppFailure catch (failure) {
      _showMessage(failure.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
