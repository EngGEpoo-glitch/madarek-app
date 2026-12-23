import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/lecture_content_provider.dart';
import '../../../../core/theme/borhan_theme.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../../../../shared/models/xp_award.dart';
import '../../../celebration/domain/full_marks.dart';
import '../../../exam/data/answer_draft_store.dart';
import '../../../exam/data/exam_start_repository.dart';
import '../../../exam/presentation/widgets/exam_guard.dart';
import '../../../celebration/presentation/widgets/full_marks_celebration.dart';
import '../../../student/presentation/providers/xp_providers.dart';
import '../widgets/assessment_type_shapes.dart';
import '../widgets/question_image.dart';

class TakeQuizPage extends ConsumerStatefulWidget {
  const TakeQuizPage({super.key, required this.quizId});

  final String quizId;

  @override
  ConsumerState<TakeQuizPage> createState() => _TakeQuizPageState();
}

class _TakeQuizPageState extends ConsumerState<TakeQuizPage> {
  final _answers = <String, String>{};

  /// The id of this attempt. It is generated once, when the screen opens, and
  /// sent with every hand-in of this attempt: a retry after a lost reply
  /// rewrites the same document instead of handing the work in twice. A draft
  /// found on the phone brings its own id back, so an attempt that survived the
  /// app closing is still one attempt.
  String _attemptId = DateTime.now().microsecondsSinceEpoch.toString();
  final _shortAnswers = <String, TextEditingController>{};
  Timer? _timer;
  int? _remainingSeconds;

  /// The clock label alone listens to this, so the per-second tick does
  /// not rebuild every question card on the page.
  final ValueNotifier<int?> _clock = ValueNotifier(null);
  bool _timerRunning = false;
  bool _confirmingSubmit = false;

  /// The teacher-set duration, kept so the timer bar can show how much of
  /// it is left. Set from the quiz itself, never from the clock.
  int _totalSeconds = 0;
  bool _untimed = false;
  bool _submitting = false;
  bool _submitted = false;
  String? _preparedQuizId;
  LectureQuiz? _quiz;
  List<QuizQuestion>? _orderedQuestions;

  // A timed assessment is only solvable once its start is recorded on the
  // server: the rules measure the time limit from that moment, so answers
  // written without one could not be handed in.
  bool _starting = false;
  bool _startFailed = false;
  bool _alreadySubmitted = false;
  bool _timeUp = false;

  /// One-question-at-a-time solving (a per-question quiz, a no-back
  /// exam): which question is on screen, and which quiz questions are
  /// already answered and locked with their result showing.
  int _currentIndex = 0;
  final _lockedQuestions = <String>{};
  final _timedOutQuestions = <String>{};
  final _shownHints = <String>{};

  /// Hand-ins already spent on this homework, from the recorded start.
  int _attemptsUsed = 0;

  /// The per-question clock of a quiz, separate from the whole-quiz
  /// clock so each question gets its own seconds.
  Timer? _questionTimer;
  int? _questionRemaining;
  final ValueNotifier<int?> _questionClock = ValueNotifier(null);

  @override
  void dispose() {
    _timer?.cancel();
    _questionTimer?.cancel();
    _clock.dispose();
    _questionClock.dispose();
    for (final controller in _shortAnswers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quiz = ref.watch(quizByIdProvider(widget.quizId));
    // Solving an exam happens inside the guard: screenshots are blocked, the
    // page cannot be left by accident, and leaving the app is called out.
    return ExamGuard(
      quizId: widget.quizId,
      child: Scaffold(
        appBar: AppBar(title: const Text('حل الاختبار')),
        body: quiz.when(
          loading: () => const LoadingView(),
          error: (error, stackTrace) => ErrorView(
            message: error is AppFailure
                ? error.message
                : 'تعذر تحميل الاختبار.',
            onRetry: () => ref.invalidate(quizByIdProvider(widget.quizId)),
          ),
          data: (item) {
            _prepare(item);
            if (_alreadySubmitted) {
              return _ClosedNotice(
                icon: Icons.task_alt_rounded,
                title: 'سلّمت هذا الاختبار بالفعل',
                body:
                    item.type == QuizType.homework &&
                        item.effectiveMaxAttempts > 1
                    ? 'خلصت محاولات تسليم الواجب ده (${item.effectiveMaxAttempts}). '
                          'وصلت إجاباتك الأخيرة إلى المدرس، وتظهر درجتك '
                          'بعد التصحيح.'
                    : 'وصلت إجاباتك إلى المدرس، والتسليم مرة واحدة. '
                          'تظهر درجتك بعد التصحيح.',
              );
            }
            final duePassed =
                item.type == QuizType.homework &&
                item.dueAt != null &&
                !_submitted &&
                DateTime.now().isAfter(item.dueAt!);
            if (_timeUp || duePassed) {
              return _ClosedNotice(
                icon: Icons.timer_off_outlined,
                title: duePassed
                    ? 'عدّى معاد تسليم الواجب'
                    : 'انتهى وقت الاختبار',
                body: duePassed
                    ? 'آخر معاد لتسليم الواجب ده كان '
                          '${_formatDueAt(item.dueAt!)}، فلا يمكن الحل أو '
                          'التسليم الآن.'
                    : 'الوقت المتاح لهذا الاختبار انتهى قبل أن تسلّم إجاباتك، '
                          'فلا يمكن الحل الآن.',
              );
            }
            if (_startFailed) {
              return _ClosedNotice(
                icon: Icons.wifi_off_rounded,
                title: 'تعذر بدء الاختبار',
                body:
                    'لم نتمكن من تسجيل وقت بداية الاختبار، ومن غير تسجيله '
                    'لا يمكن تسليم الإجابات. تحقق من اتصالك وحاول مرة أخرى.',
                action: FilledButton(
                  onPressed: _retryStart,
                  child: const Text('حاول مرة أخرى'),
                ),
              );
            }
            if (_starting || (!_untimed && _remainingSeconds == null)) {
              return const LoadingView();
            }
            final questions = _questionsFor(item);
            if (questions.isEmpty) {
              return const Center(
                child: Text('لا توجد أسئلة في هذا الاختبار.'),
              );
            }
            return _solvingBody(item, questions);
          },
        ),
      ),
    );
  }

  bool get _oneByOne =>
      (_quiz?.perQuestion ?? false) || (_quiz?.noBack ?? false);

  String _headerSubtitle(LectureQuiz quiz, List<QuizQuestion> questions) {
    switch (quiz.type) {
      case QuizType.quiz:
        return quiz.perQuestion
            ? 'السؤال ${_currentIndex + 1} من ${questions.length} • '
                  'نتيجة كل سؤال فورًا'
            : 'كويز • النتيجة بتظهر فورًا بعد التسليم';
      case QuizType.homework:
        final parts = <String>[
          if (quiz.dueAt != null)
            'التسليم لحد ${_formatDueAtShort(quiz.dueAt!)}'
          else
            'واجب تحلّه في البيت على مهلك',
          if (quiz.effectiveMaxAttempts > 1)
            'المحاولة ${_attemptsUsed + 1} من ${quiz.effectiveMaxAttempts}',
        ];
        return parts.join(' • ');
      case QuizType.exam:
        return quiz.noBack
            ? 'السؤال ${_currentIndex + 1} من ${questions.length} • مفيش رجوع'
            : 'امتحان رسمي • محاولة واحدة، والنتيجة بعد التصحيح';
    }
  }

  static String _formatDueAtShort(DateTime dueAt) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${dueAt.year}/${two(dueAt.month)}/${two(dueAt.day)} '
        '${two(dueAt.hour)}:${two(dueAt.minute)}';
  }

  static String _formatDueAt(DateTime dueAt) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${dueAt.year}/${two(dueAt.month)}/${two(dueAt.day)} '
        'الساعة ${two(dueAt.hour)}:${two(dueAt.minute)}';
  }

  Widget _solvingBody(LectureQuiz quiz, List<QuizQuestion> questions) {
    final oneByOne = _oneByOne;
    final index = _currentIndex.clamp(0, questions.length - 1);
    return Column(
      children: [
        const ExamModeBanner(),
        AssessmentTypeHeader(
          type: quiz.type,
          title: quiz.title,
          subtitle: _headerSubtitle(quiz, questions),
        ),
        const SizedBox(height: 10),
        // The clock gets its own calm, prominent card. Only this card
        // listens to the per-second tick, so the questions below are not
        // rebuilt every second. A per-question quiz clocks the question
        // on screen; homework with a deadline shows the deadline instead
        // of a countdown, because it is solved over days, not minutes.
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: quiz.perQuestion
              ? ValueListenableBuilder<int?>(
                  valueListenable: _questionClock,
                  builder: (context, remaining, _) => _TimerCard(
                    remaining: remaining,
                    total: quiz.perQuestionSeconds ?? 0,
                    label: 'وقت السؤال',
                    accent: BorhanColors.of(context).goldDeep,
                    dangerAtSeconds: 5,
                  ),
                )
              : quiz.type == QuizType.homework && quiz.dueAt != null
              ? _DueCard(
                  dueAt: quiz.dueAt!,
                  attemptsUsed: _attemptsUsed,
                  maxAttempts: quiz.effectiveMaxAttempts,
                )
              : ValueListenableBuilder<int?>(
                  valueListenable: _clock,
                  builder: (context, remaining, _) =>
                      _TimerCard(remaining: remaining, total: _totalSeconds),
                ),
        ),
        if (oneByOne)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                quiz.type == QuizType.quiz ? BorhanRadius.pill : 3,
              ),
              child: LinearProgressIndicator(
                key: const Key('question-progress'),
                value: (index + 1) / questions.length,
                minHeight: 8,
                backgroundColor: BorhanColors.of(context).inset,
                valueColor: AlwaysStoppedAnimation<Color>(
                  AssessmentShapes.accent(BorhanColors.of(context), quiz.type),
                ),
              ),
            ),
          ),
        Expanded(
          child: oneByOne
              ? ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [_questionCard(questions[index], index)],
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: questions.length,
                  itemBuilder: (context, i) => _questionCard(questions[i], i),
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: oneByOne
                ? _oneByOneActions(quiz, questions, index)
                : SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const Key('submit-quiz'),
                      onPressed: _submitting || _submitted
                          ? null
                          : () => _confirmSubmit(questions),
                      child: Text(_submitting ? 'جارٍ التسليم...' : 'التسليم'),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  /// The way forward in one-question-at-a-time solving. A quiz question
  /// must be answered (or time out) and its result seen before moving
  /// on; an exam question must be answered or deliberately left empty,
  /// and either way there is no coming back to it.
  Widget _oneByOneActions(
    LectureQuiz quiz,
    List<QuizQuestion> questions,
    int index,
  ) {
    final question = questions[index];
    final last = index == questions.length - 1;
    final answered = (_answers[question.id] ?? '').trim().isNotEmpty;
    final canMove = quiz.perQuestion
        ? _lockedQuestions.contains(question.id)
        : answered;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            key: Key(last ? 'submit-quiz' : 'next-question'),
            onPressed: _submitting || _submitted || !canMove
                ? null
                : () {
                    if (last) {
                      _confirmSubmit(questions);
                    } else {
                      setState(() => _currentIndex = index + 1);
                      if (quiz.perQuestion) _startQuestionTimer();
                    }
                  },
            child: Text(
              _submitting
                  ? 'جارٍ التسليم...'
                  : last
                  ? 'التسليم'
                  : 'التالي',
            ),
          ),
        ),
        if (quiz.noBack && !answered && !last)
          TextButton(
            key: const Key('skip-question'),
            onPressed: _submitting || _submitted
                ? null
                : () => setState(() => _currentIndex = index + 1),
            child: const Text('سيب السؤال ده فاضي وكمل — مش هتقدر ترجع له'),
          ),
      ],
    );
  }

  static const _optionLetters = ['أ', 'ب', 'ج', 'د', 'هـ', 'و', 'ز', 'ح'];

  /// One question in its type's shape: golden and round for a quiz, on
  /// notebook paper for homework, inside a double navy frame for an
  /// exam. The options keep the same shape language, with a letter chip
  /// in the type's own outline.
  Widget _questionCard(QuizQuestion question, int index) {
    final quiz = _quiz;
    final type = quiz?.type ?? QuizType.quiz;
    final colors = BorhanColors.of(context);
    final locked = _lockedQuestions.contains(question.id);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                question.text.trim().isEmpty
                    ? '${index + 1}.'
                    : '${index + 1}. ${question.text}',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: _oneByOne ? 19 : 16,
                  height: 1.6,
                  color: colors.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(
                  AssessmentShapes.optionRadius(type),
                ),
                border: Border.all(
                  color: AssessmentShapes.accent(colors, type),
                  width: 1.5,
                ),
              ),
              child: Text(
                '${question.points} درجة',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AssessmentShapes.accent(colors, type),
                ),
              ),
            ),
          ],
        ),
        // The image sits above the choices, view-only: tap zooms inside
        // the app, and the Drive link itself is never shown.
        if (question.hasImage) ...[
          const SizedBox(height: 10),
          QuestionImage(imageDriveId: question.imageDriveId),
          const SizedBox(height: 6),
        ],
        const SizedBox(height: 8),
        if (question.type == QuizQuestionType.multipleChoice)
          RadioGroup<String>(
            groupValue: _answers[question.id],
            onChanged: (value) {
              if (_submitted || locked || value == null) return;
              setState(() => _answers[question.id] = value);
              _saveDraft();
              if (quiz?.perQuestion ?? false) _lockQuizQuestion(question);
            },
            child: Column(
              children: [
                for (final (optionIndex, option) in question.options.indexed)
                  _optionTile(question, option, optionIndex, type, locked),
              ],
            ),
          )
        else ...[
          TextField(
            controller: _shortAnswers.putIfAbsent(
              question.id,
              TextEditingController.new,
            ),
            enabled: !_submitted && !locked,
            onChanged: (value) {
              _answers[question.id] = value;
              _saveDraft();
              // The way forward in an exam waits for an answer.
              if (quiz?.noBack ?? false) setState(() {});
            },
            decoration: const InputDecoration(labelText: 'اكتب إجابتك'),
          ),
          if ((quiz?.perQuestion ?? false) && !locked) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                key: Key('confirm-answer-${question.id}'),
                onPressed: () => _lockQuizQuestion(question),
                child: const Text('تأكيد الإجابة'),
              ),
            ),
          ],
        ],
        if ((quiz?.perQuestion ?? false) && locked) ...[
          const SizedBox(height: 12),
          _quizFeedback(question),
        ],
        if (type == QuizType.homework && question.hasHint) ...[
          const SizedBox(height: 12),
          if (_shownHints.contains(question.id))
            Container(
              key: Key('hint-box-${question.id}'),
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.blueSoft,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.blue, width: 1.5),
              ),
              child: Text(
                'تلميح: ${question.hint}',
                style: TextStyle(
                  color: colors.blue,
                  fontWeight: FontWeight.w700,
                  height: 1.7,
                ),
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: Key('hint-button-${question.id}'),
                onPressed: () => setState(() => _shownHints.add(question.id)),
                icon: const Icon(Icons.lightbulb_outline),
                label: const Text('محتاج تلميح؟'),
              ),
            ),
        ],
        if ((quiz?.noBack ?? false)) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.lock_outline, size: 16, color: colors.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'أول ما تدوس «التالي» مش هتقدر ترجع للسؤال ده.',
                  style: TextStyle(
                    color: colors.muted,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );

    return switch (type) {
      QuizType.quiz => Container(
        key: Key('question-card-${question.id}'),
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: colors.gold.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: colors.gold, width: 2),
        ),
        child: content,
      ),
      QuizType.homework => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: NotebookPage(
          key: Key('question-card-${question.id}'),
          child: content,
        ),
      ),
      QuizType.exam => Container(
        key: Key('question-card-${question.id}'),
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: AssessmentShapes.accent(colors, QuizType.exam),
            width: 1,
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: AssessmentShapes.accent(colors, QuizType.exam),
              width: 2,
            ),
          ),
          child: content,
        ),
      ),
    };
  }

  Widget _optionTile(
    QuizQuestion question,
    String option,
    int optionIndex,
    QuizType type,
    bool locked,
  ) {
    final colors = BorhanColors.of(context);
    final selected = _answers[question.id] == option;
    final isCorrect =
        option.trim().toLowerCase() ==
        question.correctAnswer.trim().toLowerCase();
    // The result of a quiz question is shown the moment it locks: the
    // correct option turns green, a wrong pick turns red. Exam and
    // homework options never reveal correctness here; their key is not
    // on the phone at all.
    final showResult = locked && (_quiz?.perQuestion ?? false);
    final borderColor = showResult && isCorrect
        ? colors.success
        : showResult && selected
        ? colors.danger
        : selected
        ? AssessmentShapes.accent(colors, type)
        : colors.hairline;
    final tileColor = showResult && isCorrect
        ? colors.success.withValues(alpha: 0.12)
        : showResult && selected
        ? colors.danger.withValues(alpha: 0.10)
        : selected
        ? AssessmentShapes.accent(colors, type).withValues(alpha: 0.08)
        : colors.card;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      // Its own Material, so the tile colour and ink are not hidden by
      // the shaped card behind it.
      child: Material(
        color: Colors.transparent,
        child: RadioListTile<String>(
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          enabled: !_submitted && !locked,
          selected: selected,
          tileColor: tileColor,
          selectedTileColor: tileColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              AssessmentShapes.optionRadius(type),
            ),
            side: BorderSide(color: borderColor, width: 2),
          ),
          title: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: type == QuizType.quiz
                      ? BoxShape.circle
                      : BoxShape.rectangle,
                  borderRadius: type == QuizType.quiz
                      ? null
                      : BorderRadius.circular(
                          type == QuizType.homework ? 6 : 3,
                        ),
                  border: Border.all(
                    color: AssessmentShapes.accent(colors, type),
                    width: 2,
                  ),
                  color: type == QuizType.quiz
                      ? colors.gold.withValues(alpha: 0.15)
                      : Colors.transparent,
                ),
                child: Text(
                  optionIndex < _optionLetters.length
                      ? _optionLetters[optionIndex]
                      : '${optionIndex + 1}',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: AssessmentShapes.accent(colors, type),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(option)),
              if (showResult && isCorrect)
                Icon(Icons.check_circle, color: colors.success),
              if (showResult && selected && !isCorrect)
                Icon(Icons.cancel, color: colors.danger),
            ],
          ),
          value: option,
        ),
      ),
    );
  }

  /// The immediate result of a locked quiz question.
  Widget _quizFeedback(QuizQuestion question) {
    final colors = BorhanColors.of(context);
    final answer = (_answers[question.id] ?? '').trim();
    final correct =
        answer.isNotEmpty &&
        answer.toLowerCase() == question.correctAnswer.trim().toLowerCase();
    final timedOut = _timedOutQuestions.contains(question.id);
    final (Color color, String text) = correct
        ? (
            colors.success,
            'صح! +${question.points} '
                '${question.points == 1 ? 'نقطة' : 'نقط'}.',
          )
        : timedOut
        ? (
            colors.danger,
            'الوقت خلص! الإجابة الصح: ${question.correctAnswer}. '
                'في الكويز اللي فات فات.',
          )
        : (
            colors.danger,
            'غلط، الإجابة الصح: ${question.correctAnswer}. '
                'في الكويز مفيش محاولة تانية للسؤال ده.',
          );
    return Container(
      key: Key('quiz-feedback-${question.id}'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w900,
          height: 1.7,
        ),
      ),
    );
  }

  /// Locks the quiz question on screen and shows its result at once.
  void _lockQuizQuestion(QuizQuestion question) {
    _questionTimer?.cancel();
    setState(() => _lockedQuestions.add(question.id));
    _saveDraft();
  }

  /// Starts the per-question clock for the question on screen. When it
  /// runs out the question locks as timed out and its result shows; the
  /// student moves on themselves, so the feedback is never skipped.
  void _startQuestionTimer() {
    final quiz = _quiz;
    final seconds = quiz?.perQuestionSeconds ?? 0;
    _questionTimer?.cancel();
    if (quiz == null || !quiz.perQuestion || seconds <= 0) return;
    final questions = _questionsFor(quiz);
    if (_currentIndex >= questions.length) return;
    final question = questions[_currentIndex];
    if (_lockedQuestions.contains(question.id)) return;
    _questionRemaining = seconds;
    _questionClock.value = seconds;
    _questionTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _submitted || _submitting) return;
      final remaining = _questionRemaining ?? 0;
      if (remaining <= 1) {
        timer.cancel();
        _questionRemaining = 0;
        _questionClock.value = 0;
        if (!_lockedQuestions.contains(question.id)) {
          setState(() {
            _timedOutQuestions.add(question.id);
            _lockedQuestions.add(question.id);
            _answers.putIfAbsent(question.id, () => '');
          });
          _saveDraft();
        }
      } else {
        _questionRemaining = remaining - 1;
        _questionClock.value = remaining - 1;
      }
    });
  }

  /// Everything that must happen once per quiz, done on the first build that
  /// has the quiz: the question order, the recorded start, the clock.
  void _prepare(LectureQuiz quiz) {
    if (_preparedQuizId == quiz.id) return;
    _preparedQuizId = quiz.id;
    _quiz = quiz;
    _totalSeconds = quiz.timeLimitMinutes * 60;
    _orderedQuestions = List.of(quiz.questions);
    if (quiz.randomizeQuestions) _orderedQuestions!.shuffle(math.Random());
    unawaited(_restoreDraft(quiz));

    if (quiz.type == QuizType.quiz) {
      // A practice quiz is marked on the device and may be retaken, so it needs
      // no recorded start and the phone's own clock is enough. A
      // per-question quiz clocks each question on its own; an older quiz
      // keeps its whole-quiz clock and question list.
      if (quiz.perQuestion) {
        _untimed = true;
        _startQuestionTimer();
      } else {
        _startTimer(quiz.timeLimitMinutes * 60);
      }
      return;
    }
    _starting = true;
    _recordStart(quiz);
  }

  /// Brings back what the student had written before the screen was closed.
  ///
  /// The answers and the attempt id are read together: the attempt continues, so
  /// the hand-in that follows is the same submission. A draft that cannot be
  /// read is treated as no draft at all.
  Future<void> _restoreDraft(LectureQuiz quiz) async {
    final owner = ref.read(draftOwnerProvider);
    if (owner.isEmpty) return;
    final draft = await ref
        .read(answerDraftStoreProvider)
        .read(owner: owner, quizId: quiz.id);
    if (draft == null || !mounted || _submitted) return;
    setState(() {
      _attemptId = draft.attemptId;
      _answers.addAll(draft.answers);
      for (final entry in draft.answers.entries) {
        if (entry.value.isEmpty) continue;
        _shortAnswers.putIfAbsent(entry.key, TextEditingController.new).text =
            entry.value;
      }
      // One question at a time resumes at the first unanswered question:
      // the ones before it are answered and, in an exam, cannot be
      // returned to; in a quiz they are locked with their result.
      if (_oneByOne) {
        final questions = _questionsFor(quiz);
        final firstOpen = questions.indexWhere(
          (q) => (_answers[q.id] ?? '').trim().isEmpty,
        );
        if (quiz.perQuestion) {
          for (final q in questions) {
            if ((_answers[q.id] ?? '').trim().isNotEmpty) {
              _lockedQuestions.add(q.id);
            }
          }
        }
        _currentIndex = firstOpen == -1 ? questions.length - 1 : firstOpen;
      }
    });
    if (quiz.perQuestion) _startQuestionTimer();
  }

  /// Writes the answers down as they are typed. Failing to save is not worth
  /// interrupting the student for: the screen still holds them.
  void _saveDraft() {
    final quiz = _quiz;
    final owner = ref.read(draftOwnerProvider);
    if (quiz == null || _submitted || owner.isEmpty) return;
    final draft = QuizAnswerDraft(
      quizId: quiz.id,
      attemptId: _attemptId,
      answers: Map.of(_answers),
      savedAt: DateTime.now(),
    );
    unawaited(
      ref
          .read(answerDraftStoreProvider)
          .save(owner: owner, draft: draft)
          .catchError((Object _) {}),
    );
  }

  Future<void> _recordStart(LectureQuiz quiz) async {
    try {
      final start = await ref
          .read(examStartRepositoryProvider)
          .startOrResume(
            quizId: quiz.id,
            teacherId: quiz.teacherId,
            maxAttempts: quiz.effectiveMaxAttempts,
          );
      if (!mounted) return;
      if (start.startedAt == null) {
        // No recorded start means the hand-in would be refused later, so the
        // assessment does not open on a clock the server knows nothing about.
        setState(() {
          _starting = false;
          _startFailed = true;
        });
        return;
      }
      // Homework with a deadline is not measured from when it was first
      // opened: there is no sitting clock to run out, only the deadline
      // the rules measure the hand-in against.
      final hasDeadline = quiz.type == QuizType.homework && quiz.dueAt != null;
      final remaining = hasDeadline
          ? null
          : start.remainingSeconds(
              timeLimitMinutes: quiz.timeLimitMinutes,
              now: DateTime.now(),
            );
      setState(() {
        _starting = false;
        _startFailed = false;
        _alreadySubmitted = start.alreadySubmitted;
        _attemptsUsed = start.attemptsUsed;
        _timeUp = !start.alreadySubmitted && remaining == 0;
        _untimed = !start.alreadySubmitted && remaining == null;
        // A homework retry starts from the answers already handed in,
        // unless a newer draft on this phone already filled the page.
        if (quiz.type == QuizType.homework &&
            _answers.isEmpty &&
            start.previousAnswers.isNotEmpty) {
          _answers.addAll(start.previousAnswers);
          for (final entry in start.previousAnswers.entries) {
            if (entry.value.isEmpty) continue;
            _shortAnswers
                    .putIfAbsent(entry.key, TextEditingController.new)
                    .text =
                entry.value;
          }
        }
      });
      if (!start.alreadySubmitted && (remaining ?? 0) > 0) {
        _startTimer(remaining!);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _startFailed = true;
      });
    }
  }

  void _retryStart() {
    final quiz = _quiz;
    if (quiz == null) return;
    setState(() {
      _startFailed = false;
      _starting = true;
    });
    _recordStart(quiz);
  }

  /// Starts the countdown at [seconds]. A non-positive limit means the
  /// assessment has no clock, which must never turn into an instant hand-in.
  void _startTimer(int seconds) {
    if (_timerRunning) return;
    if (seconds <= 0) {
      _untimed = true;
      return;
    }
    _timerRunning = true;
    _remainingSeconds = seconds;
    _clock.value = seconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _submitted || _submitting) return;
      final remaining = _remainingSeconds ?? 0;
      if (remaining <= 1) {
        timer.cancel();
        _remainingSeconds = 0;
        _clock.value = 0;
        // Time is up: the hand-in is automatic, confirmation or not. If the
        // confirmation dialog is open it closes first so the result dialog
        // is not stacked under it.
        if (_confirmingSubmit && mounted) {
          Navigator.of(context).pop(false);
        }
        _submit();
      } else {
        _remainingSeconds = remaining - 1;
        _clock.value = remaining - 1;
      }
    });
  }

  List<QuizQuestion> _questionsFor(LectureQuiz quiz) =>
      _orderedQuestions ?? quiz.questions;

  /// Asks before handing in, with the count that matters: how many
  /// questions are answered and how many are still empty. The automatic
  /// hand-in when time runs out does not pass through here.
  Future<void> _confirmSubmit(List<QuizQuestion> questions) async {
    if (_submitting || _submitted || _confirmingSubmit) return;
    final answered = questions
        .where((q) => (_answers[q.id] ?? '').trim().isNotEmpty)
        .length;
    final left = questions.length - answered;
    _confirmingSubmit = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final colors = BorhanColors.of(context);
        return AlertDialog(
          backgroundColor: colors.card,
          title: const Text('تسليم الإجابات؟'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('جاوبت على $answered من ${questions.length} سؤال.'),
              const SizedBox(height: 6),
              if (left > 0)
                Text(
                  'لسه فاضل $left ${left == 1 ? 'سؤال' : 'أسئلة'} من غير إجابة.',
                  style: TextStyle(
                    color: colors.danger,
                    fontWeight: FontWeight.w700,
                  ),
                )
              else
                Text(
                  'جاوبت على كل الأسئلة.',
                  style: TextStyle(
                    color: colors.success,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              const SizedBox(height: 6),
              Text(
                _quiz?.type == QuizType.homework &&
                        _attemptsUsed + 1 < (_quiz?.effectiveMaxAttempts ?? 1)
                    ? 'دي المحاولة ${_attemptsUsed + 1} من '
                          '${_quiz!.effectiveMaxAttempts}. تقدر تعدّل '
                          'وتسلّم تاني بعدها، لحد ما المحاولات تخلص أو '
                          'يعدّي معاد التسليم.'
                    : 'مش هتقدر تعدّل إجاباتك بعد التسليم. متأكد؟',
                style: TextStyle(color: colors.muted),
              ),
            ],
          ),
          actions: [
            TextButton(
              key: const Key('cancel-submit'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('أكمّل الحل'),
            ),
            FilledButton(
              key: const Key('confirm-submit'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('موافق، سلّم'),
            ),
          ],
        );
      },
    );
    _confirmingSubmit = false;
    if (confirmed == true && mounted) await _submit();
  }

  Future<void> _submit() async {
    final quiz = _quiz;
    if (quiz == null || _submitting || _submitted) return;
    _timer?.cancel();
    setState(() => _submitting = true);
    try {
      final result = await ref
          .read(lectureContentRepositoryProvider)
          .submitQuiz(
            quizId: quiz.id,
            answers: Map.of(_answers),
            attemptId: _attemptId,
          );
      // The server has the hand-in: the answers on the phone are no longer the
      // only copy of the student's work.
      final draftOwner = ref.read(draftOwnerProvider);
      unawaited(
        ref
            .read(answerDraftStoreProvider)
            .clear(owner: draftOwner, quizId: quiz.id)
            .catchError((Object _) {}),
      );
      final awardedPoints = await _awardQuizXp(quiz, result.submissionId);
      if (!mounted) return;
      setState(() => _submitted = true);
      // A full mark is the one result worth stopping for: everything else
      // keeps the plain dialog.
      final fullMarks = FullMarksAward.from(
        score: result.score,
        totalScore: result.totalScore,
        points: awardedPoints,
      );
      if (fullMarks != null) {
        await showFullMarksCelebration(context, fullMarks);
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: Text(result.score == null ? 'تم التسليم' : 'نتيجة الاختبار'),
          content: Text(
            [
              result.score == null
                  ? 'وصلت إجاباتك إلى المدرس. '
                        'تظهر الدرجة بعد التصحيح من ${result.totalScore} درجة. '
                        'المحاضرة التالية هتفتح لو عدّيت 70٪ بعد التصحيح.'
                        '${quiz.type == QuizType.homework && _attemptsUsed + 1 < quiz.effectiveMaxAttempts ? '\nدي كانت المحاولة ${_attemptsUsed + 1} من ${quiz.effectiveMaxAttempts}، وتقدر تفتح الواجب وتعدّل وتسلّم تاني.' : ''}'
                  : 'درجتك: ${result.score} من ${result.totalScore}',
              if (result.score != null)
                result.totalScore > 0 &&
                        result.score! * 10 > result.totalScore * 7
                    ? 'عدّيت 70٪، المحاضرة التالية اتفتحت.'
                    : 'لسه المحاضرة التالية مقفولة — لازم تعدّي 70٪ في الكويز.',
              if (awardedPoints != null) 'ربحت ${xpPointsLabel(awardedPoints)}',
            ].join('\n'),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('حسنًا'),
            ),
          ],
        ),
      );
      // Handed in and confirmed: leave the assessment page on its own,
      // no back-arrow hunt for the student.
      if (mounted) Navigator.of(context).pop(true);
    } on AppFailure catch (failure) {
      if (mounted) {
        // The rules refuse a hand-in for several reasons and say none of them.
        // The clock is the one this screen can answer for, so it names it.
        final outOfTime = (_remainingSeconds ?? 1) <= 0;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                outOfTime
                    ? 'انتهى وقت الاختبار قبل أن يصل تسليمك.'
                    : failure.message,
              ),
            ),
          );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// XP is a bonus on top of the submitted answers, so a failure here must not
  /// turn a successful hand-in into an error.
  Future<int?> _awardQuizXp(LectureQuiz quiz, String submissionId) async {
    try {
      final award = await ref
          .read(xpRepositoryProvider)
          .awardForQuiz(
            quizId: quiz.id,
            quizType: quiz.type,
            submissionId: submissionId,
          );
      if (award == null) return null;
      ref.read(studentXpProvider.notifier).recordAward(award);
      ref.invalidate(passedQuizGateLectureIdsProvider);
      return award.points;
    } on AppFailure {
      return null;
    }
  }
}

/// The remaining time, calm and prominent: a labelled card with the time in
/// large figures and a bar showing how much of the teacher-set duration is
/// left. It turns red only in the last minute; an untimed assessment says
/// so plainly and shows no bar.
class _TimerCard extends StatelessWidget {
  const _TimerCard({
    required this.remaining,
    required this.total,
    this.label = 'الوقت المتبقي',
    this.accent,
    this.dangerAtSeconds = 60,
  });

  final int? remaining;
  final int total;
  final String label;

  /// The bar's colour before the last minute: blue by default, gold for
  /// a per-question quiz.
  final Color? accent;

  /// Seconds left at which the clock turns red: the last minute of a
  /// whole assessment, the last seconds of a quiz question.
  final int dangerAtSeconds;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    final left = remaining;
    final lastMinute = left != null && left <= dangerAtSeconds;
    final accent = lastMinute ? colors.danger : (this.accent ?? colors.blue);
    return Container(
      key: const Key('quiz-timer'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(BorhanRadius.card),
        border: Border.all(color: lastMinute ? colors.danger : colors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.timer_outlined, size: 20, color: accent),
              const SizedBox(width: 8),
              Text(
                label,
                style: BorhanType.bodySmall.copyWith(color: colors.muted),
              ),
              const Spacer(),
              Text(
                left == null ? 'بدون وقت' : _format(left),
                key: const Key('quiz-timer-label'),
                style: BorhanType.figure.copyWith(
                  fontSize: 24,
                  color: lastMinute ? colors.danger : colors.ink,
                ),
              ),
            ],
          ),
          if (left != null && total > 0) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(BorhanRadius.pill),
              child: LinearProgressIndicator(
                key: const Key('quiz-timer-bar'),
                value: (left / total).clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: colors.inset,
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _format(int seconds) {
    final minutes = seconds ~/ 60;
    final remainder = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:'
        '${remainder.toString().padLeft(2, '0')}';
  }
}

/// Homework's deadline, in place of a countdown: the last moment a
/// hand-in is accepted and how many attempts are spent.
class _DueCard extends StatelessWidget {
  const _DueCard({
    required this.dueAt,
    required this.attemptsUsed,
    required this.maxAttempts,
  });

  final DateTime dueAt;
  final int attemptsUsed;
  final int maxAttempts;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Container(
      key: const Key('homework-due'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: AssessmentShapes.paper(colors),
        borderRadius: BorderRadius.circular(BorhanRadius.card),
        border: Border.all(color: colors.blue, width: 1.5),
      ),
      child: Row(
        children: [
          Icon(Icons.event_outlined, size: 20, color: colors.blue),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'آخر معاد للتسليم',
                  style: BorhanType.bodySmall.copyWith(color: colors.muted),
                ),
                Text(
                  _TakeQuizPageState._formatDueAt(dueAt),
                  key: const Key('homework-due-label'),
                  style: BorhanType.cardTitle.copyWith(
                    color: colors.ink,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
          if (maxAttempts > 1)
            Text(
              'المحاولة ${attemptsUsed + 1} من $maxAttempts',
              style: TextStyle(color: colors.blue, fontWeight: FontWeight.w900),
            ),
        ],
      ),
    );
  }
}

/// A screen that says why this assessment cannot be solved, instead of showing
/// a form whose answers could not be handed in.
class _ClosedNotice extends StatelessWidget {
  const _ClosedNotice({
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: theme.colorScheme.primary),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 8),
            Text(body, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 18), action!],
          ],
        ),
      ),
    );
  }
}
