import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/borhan_theme.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/lecture_provider.dart';
import '../../../../core/widgets/app_message.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/lecture.dart';
import '../../../../shared/utils/date_label.dart';
import '../../../reports/presentation/providers/parent_reports_providers.dart';
import '../../domain/models/student_question.dart';
import '../providers/questions_providers.dart';

/// The questions students sent from a lecture with "اسأل المدرس".
///
/// Before this screen existed the question was written to Firestore and read by
/// nobody, so it never reached the teacher. The rules already let the lecture's
/// teacher read and answer it, so nothing in Firebase had to change.
class TeacherQuestionsPage extends ConsumerStatefulWidget {
  const TeacherQuestionsPage({super.key});

  @override
  ConsumerState<TeacherQuestionsPage> createState() =>
      _TeacherQuestionsPageState();
}

class _TeacherQuestionsPageState extends ConsumerState<TeacherQuestionsPage> {
  String? _answeringId;

  Future<void> _answer(StudentQuestion question) async {
    final reply = await showDialog<String>(
      context: context,
      builder: (context) => _AnswerDialog(question: question),
    );
    if (reply == null) return;
    if (reply.trim().isEmpty) {
      _showMessage('اكتب ردًا أولًا.');
      return;
    }
    setState(() => _answeringId = question.id);
    try {
      await ref.read(questionsRepositoryProvider).answer(question.id, reply);
      ref.invalidate(teacherQuestionsProvider);
      if (mounted) _showMessage('تم إرسال الرد للطالب.');
    } on AppFailure catch (failure) {
      if (mounted) _showMessage(failure.message);
    } finally {
      if (mounted) setState(() => _answeringId = null);
    }
  }

  void _showMessage(String message) => showAppMessage(context, message);

  @override
  Widget build(BuildContext context) {
    final questions = ref.watch(teacherQuestionsProvider);
    final lectureTitles = {
      for (final lecture
          in ref.watch(lecturesProvider).asData?.value ?? const <Lecture>[])
        lecture.id: lecture.title,
    };
    final studentNames = {
      for (final student
          in ref.watch(teacherStudentsProvider).asData?.value ?? const [])
        student.id: student.name,
    };

    return RoleDashboard(
      role: UserRole.teacher,
      child: questions.when(
        loading: () => const LoadingView(),
        error: (error, stackTrace) => ErrorView(
          message: error is AppFailure
              ? error.message
              : 'تعذر تحميل أسئلة الطلاب.',
          onRetry: () => ref.invalidate(teacherQuestionsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.question_answer_outlined,
                      size: 42,
                      color: BorhanColors.of(context).faint,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'لا توجد أسئلة من الطلاب بعد',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'أسئلة الطلاب من شاشة الفيديو تصل هنا.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: BorhanColors.of(context).muted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }
          final open = items.where((question) => question.isOpen).toList();
          final answered = items.where((question) => !question.isOpen).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            children: [
              Text(
                'أسئلة الطلاب',
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'اسأل المدرس يرسل السؤال هنا، وردك يرجع للطالب.',
                style: TextStyle(color: BorhanColors.of(context).muted),
              ),
              const SizedBox(height: 12),
              if (open.isNotEmpty) ...[
                _SectionLabel(label: 'بانتظار الرد (${open.length})'),
                for (final question in open)
                  _QuestionCard(
                    question: question,
                    lectureTitle: lectureTitles[question.lectureId],
                    studentName: studentNames[question.studentId],
                    busy: _answeringId == question.id,
                    onAnswer: () => _answer(question),
                  ),
              ],
              if (answered.isNotEmpty) ...[
                _SectionLabel(label: 'تم الرد (${answered.length})'),
                for (final question in answered)
                  _QuestionCard(
                    question: question,
                    lectureTitle: lectureTitles[question.lectureId],
                    studentName: studentNames[question.studentId],
                    busy: false,
                    onAnswer: null,
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 12, 2, 6),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: BorhanColors.of(context).muted,
        ),
      ),
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.question,
    required this.lectureTitle,
    required this.studentName,
    required this.busy,
    required this.onAnswer,
  });

  final StudentQuestion question;
  final String? lectureTitle;
  final String? studentName;
  final bool busy;
  final VoidCallback? onAnswer;

  @override
  Widget build(BuildContext context) {
    final who = studentName ?? 'طالب';
    final where = lectureTitle ?? 'محاضرة';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$who • $where',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  formatDateTimeAr(question.createdAt),
                  style: TextStyle(
                    fontSize: 11,
                    color: BorhanColors.of(context).muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(question.message),
            if (question.answer != null) ...[
              const SizedBox(height: 8),
              Container(
                key: const Key('teacher-reply'),
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  // Theme token, not a fixed light tint: the old constant
                  // stayed pale in dark mode and swallowed the reply text.
                  color: BorhanColors.of(context).blueSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'ردّك: ${question.answer}',
                  style: TextStyle(color: BorhanColors.of(context).ink),
                ),
              ),
            ],
            if (onAnswer != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton.icon(
                  onPressed: busy ? null : onAnswer,
                  icon: const Icon(Icons.reply_rounded, size: 18),
                  label: Text(busy ? 'جارٍ الإرسال...' : 'رد'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Its own widget so the text controller lives and dies with the dialog.
class _AnswerDialog extends StatefulWidget {
  const _AnswerDialog({required this.question});

  final StudentQuestion question;

  @override
  State<_AnswerDialog> createState() => _AnswerDialogState();
}

class _AnswerDialogState extends State<_AnswerDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('الرد على السؤال'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.question.message,
              style: TextStyle(
                color: BorhanColors.of(context).muted,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              autofocus: true,
              minLines: 2,
              maxLines: 5,
              maxLength: 2000,
              decoration: const InputDecoration(hintText: 'اكتب ردك للطالب...'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('إرسال الرد'),
        ),
      ],
    );
  }
}
