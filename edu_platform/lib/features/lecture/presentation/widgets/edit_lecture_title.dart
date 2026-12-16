import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/providers/repository_providers.dart';
import '../../../../shared/models/lecture.dart';
import '../../domain/lecture_title.dart';
import '../../domain/repositories/lecture_repository.dart';

/// Asks for a new title and saves it, or returns false when the teacher backed
/// out. The caller refreshes the lecture afterwards.
///
/// It is a separate widget so the dialog can be tested without the page's
/// providers: what matters is that an empty title never reaches Firestore and
/// that a good one arrives trimmed.
Future<bool> showEditLectureTitleDialog(
  BuildContext context, {
  required Lecture lecture,
  LectureRepository? repository,
}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) =>
        _EditLectureTitleDialog(lecture: lecture, repository: repository),
  );
  return answer ?? false;
}

class _EditLectureTitleDialog extends ConsumerStatefulWidget {
  const _EditLectureTitleDialog({required this.lecture, this.repository});

  final Lecture lecture;
  final LectureRepository? repository;

  @override
  ConsumerState<_EditLectureTitleDialog> createState() =>
      _EditLectureTitleDialogState();
}

class _EditLectureTitleDialogState
    extends ConsumerState<_EditLectureTitleDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.lecture.title,
  );
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final refusal = lectureTitleRefusal(_controller.text);
    if (refusal != null) {
      setState(() => _error = refusal);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final LectureRepository repository =
        widget.repository ?? ref.read(lectureRepositoryProvider);
    final result = await repository.updateLectureTitle(
      lectureId: widget.lecture.id,
      title: _controller.text.trim(),
    );
    if (!mounted) return;
    var failed = false;
    result.fold<void>(
      onSuccess: (_) {},
      onFailure: (failure) {
        failed = true;
        setState(() {
          _saving = false;
          _error = failure.message;
        });
      },
    );
    if (failed) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const Key('edit-lecture-title'),
      title: const Text('تعديل عنوان المحاضرة'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('edit-lecture-title-field'),
            controller: _controller,
            autofocus: true,
            maxLength: 200,
            decoration: InputDecoration(
              labelText: 'العنوان',
              errorText: _error,
            ),
          ),
          const Text(
            'التعديل بيغيّر العنوان بس. الفيديو والصف والترتيب زي ما هم.',
            style: TextStyle(fontSize: 12),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('edit-lecture-title-save'),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'بنحفظ...' : 'حفظ'),
        ),
      ],
    );
  }
}
