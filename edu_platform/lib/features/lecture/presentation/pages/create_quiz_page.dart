import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/lecture_content_provider.dart';
import '../../../../shared/models/lecture_quiz.dart';

class CreateQuizPage extends ConsumerStatefulWidget {
  const CreateQuizPage({super.key, required this.lectureId});

  final String lectureId;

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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إنشاء اختبار')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: 'عنوان الاختبار'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<QuizType>(
            initialValue: _type,
            decoration: const InputDecoration(labelText: 'النوع'),
            items: [
              for (final type in QuizType.values)
                DropdownMenuItem(value: type, child: Text(type.label)),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _type = value);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _minutes,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'المدة بالدقائق'),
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
            onPressed: () => setState(() => _questions.add(_QuestionFields())),
            icon: const Icon(Icons.add),
            label: const Text('إضافة سؤال'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ الاختبار'),
          ),
        ],
      ),
    ),
  );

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
              decoration: const InputDecoration(labelText: 'نص السؤال'),
            ),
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
    if (_title.text.trim().isEmpty || minutes == null || minutes < 1) {
      _showError('أدخل عنوانًا ومدة صحيحة.');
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
      if (fields.text.text.trim().isEmpty ||
          answer.isEmpty ||
          points == null ||
          points < 1 ||
          (fields.type == QuizQuestionType.multipleChoice &&
              (options.length < 2 || !options.contains(answer)))) {
        _showError('راجع نص السؤال، الخيارات، الإجابة الصحيحة، والدرجة.');
        return;
      }
      questions.add(
        QuizQuestion(
          id: 'q${index + 1}',
          text: fields.text.text.trim(),
          type: fields.type,
          options: options,
          correctAnswer: answer,
          points: points,
        ),
      );
    }

    setState(() => _saving = true);
    try {
      await ref
          .read(lectureContentRepositoryProvider)
          .createQuiz(
            lectureId: widget.lectureId,
            title: _title.text,
            type: _type,
            timeLimitMinutes: minutes,
            randomizeQuestions: _randomize,
            questions: questions,
          );
      ref.invalidate(lectureQuizzesProvider(widget.lectureId));
      if (mounted) context.pop(true);
    } on AppFailure catch (failure) {
      _showError(failure.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _QuestionFields {
  final text = TextEditingController();
  final options = TextEditingController();
  final answer = TextEditingController();
  final points = TextEditingController(text: '1');
  QuizQuestionType type = QuizQuestionType.multipleChoice;

  void dispose() {
    text.dispose();
    options.dispose();
    answer.dispose();
    points.dispose();
  }
}
