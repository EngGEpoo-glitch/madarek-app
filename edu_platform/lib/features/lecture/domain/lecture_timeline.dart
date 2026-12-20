import '../../../shared/models/lecture_quiz.dart';
import '../../../shared/models/quiz_result.dart';
import 'lecture_gate.dart';

/// One step on the student's lecture timeline, in the order Yousef approved:
/// watch the video, the quick quiz, the lecture exam, the summary and
/// files, then the next lecture. A step the lecture does not have (no quiz,
/// no exam, no files, no next lecture) is not shown at all — never shown
/// locked by mistake.
enum LectureStepKind { video, quiz, exam, files, nextLecture }

/// مقفولة / دورك / خلصت, plus متاحة for a step that is open but is not the
/// student's current one (the files, or the next lecture once it opens).
enum LectureStepState { locked, current, available, done }

class LectureTimelineStep {
  const LectureTimelineStep({
    required this.kind,
    required this.state,
    required this.subtitle,
  });

  final LectureStepKind kind;
  final LectureStepState state;

  /// What the student reads under the step: progress so far, or the exact
  /// reason a locked step is locked.
  final String subtitle;
}

/// Derives the timeline from the same gate numbers as [lecture_gate.dart]:
/// the quiz (and every assessment) opens at 80% watched, and the next
/// lecture needs more than 70% in the quiz — or 80% watched when the
/// lecture has no quiz. This only reads the existing state; it changes no
/// unlock rule.
List<LectureTimelineStep> lectureTimelineSteps({
  required bool hasVideo,
  required double watchedPercent,
  required bool videoCompleted,
  required List<LectureQuiz> quizzes,
  required List<QuizResult> results,
  required bool quizGatePassed,
  required int fileCount,
  required bool hasNextLecture,
}) {
  final watched = watchedPercent.clamp(0.0, 1.0);
  final watchedLabel = (watched * 100).round();
  final assessmentsOpen = quizUnlocked(watched);
  final quickQuizzes = quizzes.where((q) => q.type == QuizType.quiz).toList();
  final exams = quizzes.where((q) => q.type != QuizType.quiz).toList();

  QuizResult? resultFor(LectureQuiz quiz) {
    for (final result in results) {
      if (result.quizId == quiz.id) return result;
    }
    return null;
  }

  final quizPassed =
      quizGatePassed ||
      quickQuizzes.any((quiz) {
        final result = resultFor(quiz);
        return result != null &&
            quizPassedGate(score: result.score, totalScore: result.totalScore);
      });

  final steps = <LectureTimelineStep>[];

  // 1) مشاهدة الفيديو
  if (!hasVideo) {
    steps.add(
      const LectureTimelineStep(
        kind: LectureStepKind.video,
        state: LectureStepState.locked,
        subtitle: 'لا يوجد فيديو مضاف لهذه المحاضرة بعد.',
      ),
    );
  } else if (videoCompleted || assessmentsOpen) {
    steps.add(
      LectureTimelineStep(
        kind: LectureStepKind.video,
        state: LectureStepState.done,
        subtitle: videoCompleted
            ? 'خلصت الفيديو — أحسنت.'
            : 'شاهدت $watchedLabel٪، وعدّيت 80٪.',
      ),
    );
  } else {
    final remaining = (80 - watchedLabel).clamp(1, 80);
    steps.add(
      LectureTimelineStep(
        kind: LectureStepKind.video,
        state: LectureStepState.current,
        subtitle: watchedLabel == 0
            ? 'ابدأ من هنا — الكويز بيفتح بعد 80٪ مشاهدة.'
            : 'شاهدت $watchedLabel٪ — فاضل $remaining٪ وتوصل 80٪.',
      ),
    );
  }

  // 2) كويز سريع
  if (quickQuizzes.isNotEmpty) {
    if (quizPassed) {
      steps.add(
        const LectureTimelineStep(
          kind: LectureStepKind.quiz,
          state: LectureStepState.done,
          subtitle: 'عدّيت أكتر من 70٪ — المحاضرة الجاية مفتوحة.',
        ),
      );
    } else if (!assessmentsOpen) {
      steps.add(
        LectureTimelineStep(
          kind: LectureStepKind.quiz,
          state: LectureStepState.locked,
          subtitle: 'مقفول — أكمل 80٪ من الفيديو الأول (شاهدت $watchedLabel٪).',
        ),
      );
    } else {
      final attempted = quickQuizzes.any((q) => resultFor(q) != null);
      steps.add(
        LectureTimelineStep(
          kind: LectureStepKind.quiz,
          state: LectureStepState.current,
          subtitle: attempted
              ? 'لسه ما عدّيتش 70٪ — جرّب تاني عشان تفتح المحاضرة الجاية.'
              : 'مفتوح دلوقتي — هات أكتر من 70٪ عشان تفتح المحاضرة الجاية.',
        ),
      );
    }
  }

  // 3) امتحان المحاضرة (والواجب معاه، زي ما هو موجود)
  if (exams.isNotEmpty) {
    final allSubmitted = exams.every((q) => resultFor(q) != null);
    if (allSubmitted) {
      steps.add(
        const LectureTimelineStep(
          kind: LectureStepKind.exam,
          state: LectureStepState.done,
          subtitle: 'سلّمت — النتيجة بتظهر بعد تصحيح المدرس.',
        ),
      );
    } else if (!assessmentsOpen) {
      steps.add(
        LectureTimelineStep(
          kind: LectureStepKind.exam,
          state: LectureStepState.locked,
          subtitle: 'مقفول — أكمل 80٪ من الفيديو الأول (شاهدت $watchedLabel٪).',
        ),
      );
    } else {
      steps.add(
        LectureTimelineStep(
          kind: LectureStepKind.exam,
          state: quickQuizzes.isEmpty || quizPassed
              ? LectureStepState.current
              : LectureStepState.available,
          subtitle: 'مفتوح — سلّمه قبل ما تنقل للي بعده.',
        ),
      );
    }
  }

  // 4) ملخص وملفات — متاحة على طول، مش بوابة
  if (fileCount > 0) {
    steps.add(
      LectureTimelineStep(
        kind: LectureStepKind.files,
        state: LectureStepState.available,
        subtitle: fileCount == 1
            ? 'ملف واحد جاهز للفتح.'
            : '$fileCount ملفات جاهزة للفتح.',
      ),
    );
  }

  // 5) المحاضرة الجاية
  if (hasNextLecture) {
    final hasQuiz = quickQuizzes.isNotEmpty;
    final nextOpen = hasQuiz ? quizPassed : assessmentsOpen;
    if (nextOpen) {
      steps.add(
        const LectureTimelineStep(
          kind: LectureStepKind.nextLecture,
          state: LectureStepState.available,
          subtitle: 'مفتوحة — دوس عليها وكمّل.',
        ),
      );
    } else {
      steps.add(
        LectureTimelineStep(
          kind: LectureStepKind.nextLecture,
          state: LectureStepState.locked,
          subtitle: hasQuiz
              ? 'مقفولة — هات أكتر من 70٪ في الكويز الأول.'
              : 'مقفولة — أكمل 80٪ من فيديو المحاضرة دي الأول.',
        ),
      );
    }
  }

  return steps;
}
