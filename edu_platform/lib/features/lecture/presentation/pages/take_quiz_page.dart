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

  @override
  void dispose() {
    _timer?.cancel();
    _clock.dispose();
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
              return const _ClosedNotice(
                icon: Icons.task_alt_rounded,
                title: 'سلّمت هذا الاختبار بالفعل',
                body:
                    'وصلت إجاباتك إلى المدرس، والتسليم مرة واحدة. '
                    'تظهر درجتك بعد التصحيح.',
              );
            }
            if (_timeUp) {
              return const _ClosedNotice(
                icon: Icons.timer_off_outlined,
                title: 'انتهى وقت الاختبار',
                body:
                    'الوقت المتاح لهذا الاختبار انتهى قبل أن تسلّم إجاباتك، '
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
            return Column(
              children: [
                const ExamModeBanner(),
                ListTile(
                  title: Text(item.title),
                  subtitle: Text(item.type.label),
                ),
                // The clock gets its own calm, prominent card: a big time, a
                // progress bar of the teacher-set duration, and red only in
                // the last minute. Only this card listens to the per-second
                // tick, so the questions below are not rebuilt every second.
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                  child: ValueListenableBuilder<int?>(
                    valueListenable: _clock,
                    builder: (context, remaining, _) =>
                        _TimerCard(remaining: remaining, total: _totalSeconds),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: questions.length,
                    itemBuilder: (context, index) =>
                        _questionCard(questions[index], index),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        key: const Key('submit-quiz'),
                        onPressed: _submitting || _submitted
                            ? null
                            : () => _confirmSubmit(questions),
                        child: Text(
                          _submitting ? 'جارٍ التسليم...' : 'التسليم',
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _questionCard(QuizQuestion question, int index) => Card(
    margin: const EdgeInsets.symmetric(vertical: 8),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            question.text.trim().isEmpty
                ? '${index + 1}. (${question.points} درجة)'
                : '${index + 1}. ${question.text} (${question.points} درجة)',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          // The image sits above the choices, view-only: tap zooms inside
          // the app, and the Drive link itself is never shown.
          if (question.hasImage) ...[
            const SizedBox(height: 10),
            QuestionImage(imageDriveId: question.imageDriveId),
            const SizedBox(height: 6),
          ],
          if (question.type == QuizQuestionType.multipleChoice)
            RadioGroup<String>(
              groupValue: _answers[question.id],
              onChanged: (value) {
                if (!_submitted && value != null) {
                  setState(() => _answers[question.id] = value);
                  _saveDraft();
                }
              },
              child: Column(
                children: [
                  for (final option in question.options)
                    RadioListTile<String>(
                      contentPadding: EdgeInsets.zero,
                      enabled: !_submitted,
                      title: Text(option),
                      value: option,
                    ),
                ],
              ),
            )
          else
            TextField(
              controller: _shortAnswers.putIfAbsent(
                question.id,
                TextEditingController.new,
              ),
              enabled: !_submitted,
              onChanged: (value) {
                _answers[question.id] = value;
                _saveDraft();
              },
              decoration: const InputDecoration(labelText: 'اكتب إجابتك'),
            ),
        ],
      ),
    ),
  );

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
      // no recorded start and the phone's own clock is enough.
      _startTimer(quiz.timeLimitMinutes * 60);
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
    });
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
          .startOrResume(quizId: quiz.id, teacherId: quiz.teacherId);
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
      final remaining = start.remainingSeconds(
        timeLimitMinutes: quiz.timeLimitMinutes,
        now: DateTime.now(),
      );
      setState(() {
        _starting = false;
        _startFailed = false;
        _alreadySubmitted = start.alreadySubmitted;
        _timeUp = !start.alreadySubmitted && remaining == 0;
        _untimed = !start.alreadySubmitted && remaining == null;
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
                'بعد التسليم مش هتقدر تعدّل إجاباتك.',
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
              child: const Text('التسليم'),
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
  const _TimerCard({required this.remaining, required this.total});

  final int? remaining;
  final int total;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    final left = remaining;
    final lastMinute = left != null && left <= 60;
    final accent = lastMinute ? colors.danger : colors.blue;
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
                'الوقت المتبقي',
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
