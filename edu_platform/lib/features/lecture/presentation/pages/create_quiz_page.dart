import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/borhan_theme.dart';
import '../../../../core/widgets/app_message.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/lecture_content_provider.dart';
import '../../../../shared/drive_image_link.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../widgets/assessment_type_shapes.dart';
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
  final _perQuestionSeconds = TextEditingController(text: '20');
  final _maxAttempts = TextEditingController(text: '3');
  final _questions = <_QuestionFields>[_QuestionFields()];
  QuizType _type = QuizType.quiz;
  bool _randomize = false;
  DateTime? _dueAt;
  bool _preventBack = true;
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
        _perQuestionSeconds.text = '${quiz.perQuestionSeconds ?? 20}';
        _maxAttempts.text = '${quiz.maxAttempts ?? 3}';
        _dueAt = quiz.dueAt;
        _preventBack = quiz.preventBack ?? true;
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
    _perQuestionSeconds.dispose();
    _maxAttempts.dispose();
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
                  Text(
                    widget.isEditing
                        ? 'النوع ما بيتغيّرش بعد الإنشاء.'
                        : 'يختار الأول: كويز ولا واجب ولا امتحان؟',
                    style: BorhanType.cardTitle.copyWith(color: colors.ink),
                  ),
                  const SizedBox(height: 12),
                  AssessmentTypeSelector(
                    selected: _type,
                    enabled: !widget.isEditing,
                    onChanged: (type) => setState(() => _type = type),
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _title,
                    decoration: InputDecoration(
                      labelText: 'عنوان ${_type.label}',
                    ),
                  ),
                  const SizedBox(height: 12),
                  ..._typeFields(colors),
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

  /// The settings that belong to the chosen type alone, in its shape:
  /// seconds per question for a quiz, a deadline and attempts for
  /// homework, the whole duration and no going back for an exam.
  List<Widget> _typeFields(BorhanTokens colors) {
    switch (_type) {
      case QuizType.quiz:
        return [
          TextField(
            key: const Key('quiz-per-question-seconds'),
            controller: _perQuestionSeconds,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'وقت كل سؤال (ثواني)',
              helperText:
                  'الطالب بيحل سؤال سؤال، ونتيجة كل سؤال بتظهر له فورًا. '
                  'اللي يفوته الوقت ما يقدرش يرجع له.',
              prefixIcon: Icon(Icons.bolt),
            ),
          ),
          const SizedBox(height: 12),
        ];
      case QuizType.homework:
        return [
          ListTile(
            key: const Key('homework-due-at'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.event_outlined, color: colors.blue),
            title: const Text('آخر معاد للتسليم'),
            subtitle: Text(
              _dueAt == null
                  ? 'من غير معاد: الحل بيتحسب من وقت ما يفتح الواجب.'
                  : _formatDueAt(_dueAt!),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_dueAt != null)
                  IconButton(
                    tooltip: 'مسح المعاد',
                    onPressed: () => setState(() => _dueAt = null),
                    icon: const Icon(Icons.clear),
                  ),
                TextButton(
                  onPressed: _pickDueAt,
                  child: Text(_dueAt == null ? 'اختار معاد' : 'غيّر المعاد'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('homework-max-attempts'),
            controller: _maxAttempts,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'عدد محاولات التسليم',
              helperText:
                  'الطالب يقدر يسلّم ويعدّل ويسلّم تاني لحد عدد المحاولات '
                  'ده أو معاد التسليم، أيهما الأول.',
              prefixIcon: Icon(Icons.replay),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _minutes,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'مدة الحل بالدقائق',
              helperText: 'بتتحسب من وقت ما يفتح الواجب لو مفيش معاد تسليم.',
            ),
          ),
          const SizedBox(height: 12),
        ];
      case QuizType.exam:
        return [
          TextField(
            controller: _minutes,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'مدة الامتحان بالدقائق',
              helperText: 'وقت كلي واحد بيتحسب من لحظة ما يفتح الامتحان.',
              prefixIcon: Icon(Icons.timer_outlined),
            ),
          ),
          SwitchListTile(
            key: const Key('exam-prevent-back'),
            contentPadding: EdgeInsets.zero,
            value: _preventBack,
            title: const Text('منع الرجوع للسؤال السابق'),
            subtitle: const Text(
              'الطالب بيحل سؤال سؤال، وأول ما يدوس «التالي» ما يقدرش '
              'يرجع للي فات.',
            ),
            onChanged: (value) => setState(() => _preventBack = value),
          ),
          const SizedBox(height: 12),
        ];
    }
  }

  static String _formatDueAt(DateTime dueAt) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${dueAt.year}/${two(dueAt.month)}/${two(dueAt.day)} '
        'الساعة ${two(dueAt.hour)}:${two(dueAt.minute)}';
  }

  Future<void> _pickDueAt() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _dueAt ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        _dueAt ?? DateTime(now.year, now.month, now.day, 21),
      ),
    );
    if (time == null || !mounted) return;
    setState(
      () => _dueAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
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
            if (_type == QuizType.homework)
              TextField(
                key: Key('question-hint-$index'),
                controller: question.hint,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'تلميح للطالب (اختياري)',
                  helperText:
                      'الطالب يقدر يفتحه وهو بيحل. اكتب مساعدة، مش الإجابة.',
                  prefixIcon: Icon(Icons.lightbulb_outline),
                ),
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
    final perQuestionSeconds = _type == QuizType.quiz
        ? int.tryParse(_perQuestionSeconds.text.trim())
        : null;
    final maxAttempts = _type == QuizType.homework
        ? int.tryParse(_maxAttempts.text.trim())
        : null;
    if (_type == QuizType.quiz &&
        (perQuestionSeconds == null ||
            perQuestionSeconds < 5 ||
            perQuestionSeconds > 600)) {
      _showMessage('وقت كل سؤال لازم يكون من 5 لـ 600 ثانية.');
      return;
    }
    if (_type == QuizType.homework &&
        (maxAttempts == null || maxAttempts < 1 || maxAttempts > 10)) {
      _showMessage('عدد المحاولات لازم يكون من 1 لـ 10.');
      return;
    }
    if (_type == QuizType.homework &&
        !widget.isEditing &&
        _dueAt != null &&
        !_dueAt!.isAfter(DateTime.now())) {
      _showMessage('معاد التسليم لازم يكون في المستقبل.');
      return;
    }
    // A quiz is timed per question; the whole-quiz minutes the document
    // also carries are those seconds added up, so the two clocks can
    // never disagree.
    final minutes = _type == QuizType.quiz
        ? ((perQuestionSeconds! * _questions.length + 59) ~/ 60).clamp(1, 600)
        : int.tryParse(_minutes.text.trim());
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
      if (fields.hint.text.trim().length > 500) {
        _showMessage('تلميح السؤال ${index + 1} طويل زيادة، اختصره.');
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
          hint: _type == QuizType.homework && fields.hint.text.trim().isNotEmpty
              ? fields.hint.text.trim()
              : null,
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
          perQuestionSeconds: perQuestionSeconds,
          dueAt: _type == QuizType.homework ? _dueAt : null,
          maxAttempts: maxAttempts,
          preventBack: _type == QuizType.exam ? _preventBack : null,
        );
      } else {
        await repository.createQuiz(
          lectureId: widget.lectureId,
          title: _title.text,
          type: _type,
          timeLimitMinutes: minutes,
          randomizeQuestions: _randomize,
          questions: questions,
          perQuestionSeconds: perQuestionSeconds,
          dueAt: _type == QuizType.homework ? _dueAt : null,
          maxAttempts: maxAttempts,
          preventBack: _type == QuizType.exam ? _preventBack : null,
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
      hint = TextEditingController(),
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
      hint = TextEditingController(text: question.hint ?? ''),
      points = TextEditingController(text: '${question.points}'),
      type = question.type;

  final String? id;
  final TextEditingController text;
  final TextEditingController imageLink;
  final TextEditingController options;
  final TextEditingController answer;
  final TextEditingController hint;
  final TextEditingController points;
  QuizQuestionType type;

  void dispose() {
    text.dispose();
    imageLink.dispose();
    options.dispose();
    answer.dispose();
    hint.dispose();
    points.dispose();
  }
}
