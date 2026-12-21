import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/borhan_theme.dart';
import '../../../../core/widgets/app_message.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/lecture_content_provider.dart';
import '../../../../shared/drive_image_link.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../widgets/question_image.dart';

/// Creating an assessment, and editing one the teacher already made. The
/// form is the same because the fields are the same; editing loads the quiz
/// (answer key included, for its owner only), keeps every question's id so
/// handed-in answers still point at their question, and warns before saving
/// when students have already handed in.
class CreateQuizPage extends ConsumerStatefulWidget {
  const CreateQuizPage({super.key, required this.lectureId, this.quizId});

  final String lectureId;

  /// Null creates a new assessment; set, it edits that one.
  final String? quizId;

  bool get isEditing => quizId != null;

  @override
  ConsumerState<CreateQuizPage> createState() => _CreateQuizPageState();
}

class _CreateQuizPageState extends ConsumerState<CreateQuizPage> {
  final _title = TextEditingController();
  final _minutes = TextEditingController(text: '20');
  final _questions = <_QuestionFields>[_QuestionFields()];
  QuizType _type = QuizType.quiz;
  bool _randomize = false;
  bool _saving = false;
  bool _loading = false;
  bool _hasSubmissions = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    if (widget.isEditing) _loadForEdit();
  }

  Future<void> _loadForEdit() async {
    setState(() => _loading = true);
    try {
      final edit = await ref
          .read(lectureContentRepositoryProvider)
          .getQuizForEdit(widget.quizId!);
      if (!mounted) return;
      final quiz = edit.quiz;
      setState(() {
        _title.text = quiz.title;
        _minutes.text = '${quiz.timeLimitMinutes}';
        _type = quiz.type;
        _randomize = quiz.randomizeQuestions;
        _hasSubmissions = edit.hasSubmissions;
        for (final question in _questions) {
          question.dispose();
        }
        _questions
          ..clear()
          ..addAll(quiz.questions.map(_QuestionFields.fromQuestion));
        if (_questions.isEmpty) _questions.add(_QuestionFields());
        _loading = false;
      });
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = failure.message;
      });
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _minutes.dispose();
    for (final question in _questions) {
      question.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'تعديل الاختبار' : 'إنشاء اختبار'),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _loadError != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_loadError!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _loadForEdit,
                        child: const Text('حاول مرة أخرى'),
                      ),
                    ],
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (_hasSubmissions) ...[
                    Container(
                      key: const Key('quiz-edit-submissions-warning'),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: colors.blueSoft,
                        borderRadius: BorderRadius.circular(BorhanRadius.tile),
                        border: Border.all(color: colors.gold),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: colors.goldDeep,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'خد بالك: فيه طلاب سلّموا الاختبار ده بالفعل. '
                              'نتائجهم ودرجاتهم وفتح المحاضرة اللي بعدها '
                              '(أكتر من 70٪) هتفضل ثابتة زي ما هي، والتعديل '
                              'ده هيتطبق على اللي لسه ما سلّمش بس.',
                              style: TextStyle(
                                color: colors.ink,
                                fontWeight: FontWeight.w600,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextField(
                    controller: _title,
                    decoration: const InputDecoration(
                      labelText: 'عنوان الاختبار',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (widget.isEditing)
                    InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'النوع (مقفول)',
                        helperText: 'النوع ما بيتغيّرش بعد الإنشاء.',
                      ),
                      child: Text(_type.label),
                    )
                  else
                    DropdownButtonFormField<QuizType>(
                      initialValue: _type,
                      decoration: const InputDecoration(labelText: 'النوع'),
                      items: [
                        for (final type in QuizType.values)
                          DropdownMenuItem(
                            value: type,
                            child: Text(type.label),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _type = value);
                      },
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _minutes,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'المدة بالدقائق',
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _randomize,
                    title: const Text('ترتيب عشوائي للأسئلة'),
                    onChanged: (value) => setState(() => _randomize = value),
                  ),
                  for (var index = 0; index < _questions.length; index++)
                    _questionCard(index),
                  OutlinedButton.icon(
                    onPressed: () =>
                        setState(() => _questions.add(_QuestionFields())),
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة سؤال'),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(
                      _saving
                          ? 'جارٍ الحفظ...'
                          : widget.isEditing
                          ? 'حفظ التعديل'
                          : 'حفظ الاختبار',
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _questionCard(int index) {
    final question = _questions[index];
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: Text('السؤال ${index + 1}')),
                if (_questions.length > 1)
                  IconButton(
                    tooltip: 'حذف السؤال',
                    onPressed: () => setState(() {
                      _questions.removeAt(index).dispose();
                    }),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            TextField(
              controller: question.text,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'نص السؤال (اختياري لو فيه صورة)',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: Key('question-image-link-$index'),
              controller: question.imageLink,
              keyboardType: TextInputType.url,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'لينك صورة السؤال من درايف (اختياري)',
                hintText: 'https://drive.google.com/file/d/...',
                prefixIcon: Icon(Icons.image_outlined),
                helperText: 'اتأكد إن مشاركتها «أي حد معاه اللينك».',
              ),
            ),
            if (question.imageLink.text.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              if (driveImageIdFromLink(question.imageLink.text) == null)
                Text(
                  'ده مش لينك صورة من درايف. الصق لينك مشاركة الملف نفسه، '
                  'مش لينك فولدر.',
                  style: TextStyle(
                    color: BorhanColors.of(context).danger,
                    fontWeight: FontWeight.w600,
                  ),
                )
              else
                QuestionImage(
                  imageDriveId: driveImageIdFromLink(question.imageLink.text),
                ),
            ],
            const SizedBox(height: 8),
            DropdownButtonFormField<QuizQuestionType>(
              initialValue: question.type,
              decoration: const InputDecoration(labelText: 'نوع السؤال'),
              items: const [
                DropdownMenuItem(
                  value: QuizQuestionType.multipleChoice,
                  child: Text('اختيار من متعدد'),
                ),
                DropdownMenuItem(
                  value: QuizQuestionType.shortAnswer,
                  child: Text('إجابة قصيرة'),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => question.type = value);
              },
            ),
            if (question.type == QuizQuestionType.multipleChoice)
              TextField(
                controller: question.options,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'الخيارات (كل خيار في سطر)',
                ),
              ),
            TextField(
              controller: question.answer,
              decoration: const InputDecoration(labelText: 'الإجابة الصحيحة'),
            ),
            TextField(
              controller: question.points,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'الدرجة'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    final minutes = int.tryParse(_minutes.text.trim());
    if (_title.text.trim().isEmpty ||
        minutes == null ||
        minutes < 1 ||
        minutes > 600) {
      _showMessage('أدخل عنوانًا ومدة صحيحة.');
      return;
    }
    final questions = <QuizQuestion>[];
    for (var index = 0; index < _questions.length; index++) {
      final fields = _questions[index];
      final options = fields.type == QuizQuestionType.multipleChoice
          ? fields.options.text
                .split('\n')
                .map((option) => option.trim())
                .where((option) => option.isNotEmpty)
                .toList()
          : <String>[];
      final points = int.tryParse(fields.points.text.trim());
      final answer = fields.answer.text.trim();
      final imageLink = fields.imageLink.text.trim();
      final imageDriveId = imageLink.isEmpty
          ? null
          : driveImageIdFromLink(imageLink);
      if (imageLink.isNotEmpty && imageDriveId == null) {
        _showMessage(
          'لينك صورة السؤال ${index + 1} مش لينك ملف من درايف. '
          'راجعه أو سيبه فاضي.',
        );
        return;
      }
      if ((fields.text.text.trim().isEmpty && imageDriveId == null) ||
          answer.isEmpty ||
          points == null ||
          points < 1 ||
          (fields.type == QuizQuestionType.multipleChoice &&
              (options.length < 2 || !options.contains(answer)))) {
        _showMessage('راجع نص السؤال، الخيارات، الإجابة الصحيحة، والدرجة.');
        return;
      }
      questions.add(
        QuizQuestion(
          // An edited question keeps its id, so answers already handed in
          // still point at it in the archived version. A new question gets
          // an id no deleted question ever had.
          id: fields.id ?? 'q${DateTime.now().microsecondsSinceEpoch}-$index',
          text: fields.text.text.trim(),
          type: fields.type,
          options: options,
          correctAnswer: answer,
          points: points,
          imageDriveId: imageDriveId,
        ),
      );
    }

    setState(() => _saving = true);
    try {
      final repository = ref.read(lectureContentRepositoryProvider);
      if (widget.isEditing) {
        await repository.updateQuiz(
          quizId: widget.quizId!,
          title: _title.text,
          timeLimitMinutes: minutes,
          randomizeQuestions: _randomize,
          questions: questions,
        );
      } else {
        await repository.createQuiz(
          lectureId: widget.lectureId,
          title: _title.text,
          type: _type,
          timeLimitMinutes: minutes,
          randomizeQuestions: _randomize,
          questions: questions,
        );
      }
      ref.invalidate(lectureQuizzesProvider(widget.lectureId));
      if (widget.isEditing) {
        ref.invalidate(quizByIdProvider(widget.quizId!));
      }
      if (mounted && (GoRouter.maybeOf(context)?.canPop() ?? false)) {
        context.pop(true);
      }
    } on AppFailure catch (failure) {
      _showMessage(failure.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showMessage(String message) => showAppMessage(context, message);
}

class _QuestionFields {
  _QuestionFields()
    : id = null,
      text = TextEditingController(),
      imageLink = TextEditingController(),
      options = TextEditingController(),
      answer = TextEditingController(),
      points = TextEditingController(text: '1'),
      type = QuizQuestionType.multipleChoice;

  _QuestionFields.fromQuestion(QuizQuestion question)
    : id = question.id,
      text = TextEditingController(text: question.text),
      // Only the file id was stored; the link the teacher pasted is
      // rebuilt from it so the field reads as they left it.
      imageLink = TextEditingController(
        text: question.hasImage
            ? driveImageShareUrl(question.imageDriveId!)
            : '',
      ),
      options = TextEditingController(text: question.options.join('\n')),
      answer = TextEditingController(text: question.correctAnswer),
      points = TextEditingController(text: '${question.points}'),
      type = question.type;

  final String? id;
  final TextEditingController text;
  final TextEditingController imageLink;
  final TextEditingController options;
  final TextEditingController answer;
  final TextEditingController points;
  QuizQuestionType type;

  void dispose() {
    text.dispose();
    imageLink.dispose();
    options.dispose();
    answer.dispose();
    points.dispose();
  }
}
