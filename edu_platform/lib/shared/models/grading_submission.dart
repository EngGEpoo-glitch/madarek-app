import 'lecture_quiz.dart';

/// One handed-in assessment on its way through grading.
///
/// This is the teacher's view of a submission: the student's answers, the
/// questions with their answer key, and the marks stored so far. Students read
/// the same submission document, so [questionScores] is what the student sees
/// broken down per question, and [score] is the total the results screen shows.
class GradingSubmission {
  const GradingSubmission({
    required this.id,
    required this.quizId,
    required this.lectureId,
    required this.studentId,
    required this.studentName,
    required this.quizTitle,
    required this.type,
    required this.totalScore,
    required this.questions,
    required this.answers,
    this.score,
    this.submittedAt,
    this.gradedAt,
    this.questionScores = const {},
    this.quizVersion = 1,
  });

  final String id;
  final String quizId;
  final String lectureId;
  final String studentId;
  final String studentName;
  final String quizTitle;
  final QuizType type;
  final int totalScore;
  final List<QuizQuestion> questions;
  final Map<String, String> answers;
  final int? score;
  final DateTime? submittedAt;
  final DateTime? gradedAt;
  final Map<String, int> questionScores;

  /// The quiz version this student answered. Grading reads that version's
  /// archived questions and key, so a later teacher edit never re-bases
  /// work that was already handed in.
  final int quizVersion;

  bool get isGraded => score != null;

  /// A practice quiz is marked on the device and can be retaken, so it is not a
  /// result: it is not graded, it does not reach the parent report, and it does
  /// not count towards anything the teacher signs.
  bool get isPractice => type == QuizType.quiz;

  String answerFor(String questionId) => answers[questionId] ?? '';

  bool isAnswered(String questionId) => answerFor(questionId).trim().isNotEmpty;

  /// The mark the app would give [question] with no teacher in the loop: a
  /// multiple-choice answer earns its points when it matches the key, and a
  /// short answer only when it matches the key after trimming and lowercasing.
  ///
  /// Paraphrased short answers therefore start at zero and wait for the
  /// teacher, which is exactly why the grading screen exists.
  int autoPointsFor(QuizQuestion question) {
    final answer = answerFor(question.id).trim().toLowerCase();
    final key = question.correctAnswer.trim().toLowerCase();
    if (answer.isEmpty || key.isEmpty) return 0;
    return answer == key ? question.points : 0;
  }

  /// The mark already stored for [question], falling back to the automatic one
  /// so the teacher starts from what the app already worked out.
  int pointsFor(QuizQuestion question) =>
      questionScores[question.id] ?? autoPointsFor(question);

  /// The marks as they would be saved right now.
  Map<String, int> draftMarks() => {
    for (final question in questions) question.id: pointsFor(question),
  };

  int get draftTotal =>
      questions.fold<int>(0, (total, question) => total + pointsFor(question));

  GradingSubmission copyWith({
    Map<String, int>? questionScores,
    int? score,
    DateTime? gradedAt,
  }) => GradingSubmission(
    id: id,
    quizId: quizId,
    lectureId: lectureId,
    studentId: studentId,
    studentName: studentName,
    quizTitle: quizTitle,
    type: type,
    totalScore: totalScore,
    questions: questions,
    answers: answers,
    score: score ?? this.score,
    submittedAt: submittedAt,
    gradedAt: gradedAt ?? this.gradedAt,
    questionScores: questionScores ?? this.questionScores,
  );
}
