import '../drive_image_link.dart';

enum QuizType { quiz, exam, homework }

enum QuizQuestionType { multipleChoice, shortAnswer }

QuizQuestionType quizQuestionTypeFromString(String? value) =>
    value == 'multipleChoice'
    ? QuizQuestionType.multipleChoice
    : QuizQuestionType.shortAnswer;

class QuizQuestion {
  const QuizQuestion({
    required this.id,
    required this.text,
    required this.type,
    required this.options,
    required this.correctAnswer,
    required this.points,
    this.imageDriveId,
    this.hint,
  });

  final String id;
  final String text;
  final QuizQuestionType type;
  final List<String> options;
  final String correctAnswer;
  final int points;

  /// The Google Drive file id of the question's image, when the teacher
  /// attached one. Only the id is stored, never the share link; the
  /// display address is rebuilt from the id on a fixed Drive host. The
  /// question text may be empty when an image carries the question.
  final String? imageDriveId;

  /// A teacher-written hint the student may open while solving homework.
  /// It is part of the public question on purpose: a hint is help the
  /// teacher chose to give, never the answer key.
  final String? hint;

  bool get hasHint => hint != null && hint!.trim().isNotEmpty;

  bool get hasImage => isDriveFileId(imageDriveId);

  /// Where the image renders from, or null when there is no usable image.
  String? get imageDisplayUrl => driveImageDisplayUrl(imageDriveId);

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'type': type.name,
    'options': options,
    'correctAnswer': correctAnswer,
    'points': points,
    if (hasImage) 'imageDriveId': imageDriveId,
    if (hasHint) 'hint': hint!.trim(),
  };

  /// The question as students are allowed to see it: no answer key.
  Map<String, dynamic> toPublicJson() => {
    'id': id,
    'text': text,
    'type': type.name,
    'options': options,
    'points': points,
    if (hasImage) 'imageDriveId': imageDriveId,
    if (hasHint) 'hint': hint!.trim(),
  };

  /// The same question with its answer key filled in, for the teacher's view of
  /// an exam or homework whose key lives in the answerKey subcollection.
  QuizQuestion withCorrectAnswer(String answer) => QuizQuestion(
    id: id,
    text: text,
    type: type,
    options: options,
    correctAnswer: answer,
    points: points,
    imageDriveId: imageDriveId,
    hint: hint,
  );

  factory QuizQuestion.fromJson(Map<String, dynamic> json) => QuizQuestion(
    id: json['id'] as String? ?? '',
    text: json['text'] as String? ?? '',
    type: quizQuestionTypeFromString(json['type'] as String?),
    options: (json['options'] as List<dynamic>? ?? [])
        .whereType<String>()
        .toList(),
    correctAnswer: json['correctAnswer'] as String? ?? '',
    points: (json['points'] as num?)?.toInt() ?? 0,
    // Anything that is not a Drive file id is dropped here, so a stored
    // value can never become an arbitrary image address.
    imageDriveId: isDriveFileId(json['imageDriveId'] as String?)
        ? json['imageDriveId'] as String
        : null,
    hint: (json['hint'] as String?)?.trim().isEmpty ?? true
        ? null
        : (json['hint'] as String).trim(),
  );
}

QuizType quizTypeFromString(String? value) => switch (value) {
  'exam' => QuizType.exam,
  'homework' => QuizType.homework,
  _ => QuizType.quiz,
};

extension QuizTypeLabel on QuizType {
  String get label => switch (this) {
    QuizType.quiz => 'كويز',
    QuizType.exam => 'امتحان',
    QuizType.homework => 'واجب',
  };

  String get value => switch (this) {
    QuizType.quiz => 'quiz',
    QuizType.exam => 'exam',
    QuizType.homework => 'homework',
  };
}

class LectureQuiz {
  const LectureQuiz({
    required this.id,
    required this.lectureId,
    required this.teacherId,
    required this.title,
    required this.type,
    required this.timeLimitMinutes,
    required this.randomizeQuestions,
    required this.totalScore,
    this.questions = const [],
    this.locked = false,
    this.version = 1,
    this.perQuestionSeconds,
    this.dueAt,
    this.maxAttempts,
    this.preventBack,
  });

  final String id;
  final String lectureId;
  final String teacherId;
  final String title;
  final QuizType type;
  final int timeLimitMinutes;
  final bool randomizeQuestions;
  final int totalScore;
  final List<QuizQuestion> questions;

  /// Set by the first hand-in, in the same write that hands the work in. It
  /// records that students have answered this assessment; it no longer makes
  /// the questions final. The owning teacher may still edit them, and the
  /// edit applies to students who have not handed in yet: every edit archives
  /// the previous [version] first, and a submission keeps the version it
  /// answered, its own total and its own score, so results and the >70% gate
  /// already earned never move.
  final bool locked;

  /// Bumped on every teacher edit. Quizzes written before editing existed
  /// carry no field and are version 1.
  final int version;

  /// Quiz only: seconds the student gets for each question, one question
  /// at a time, with the result shown as soon as they answer. Null on a
  /// quiz written before this existed: that quiz keeps its whole-quiz
  /// clock ([timeLimitMinutes]) and the list of questions.
  final int? perQuestionSeconds;

  /// Homework only: the last moment a hand-in is accepted, measured on
  /// the server's clock by the rules. Null keeps the old behaviour: the
  /// sitting is measured from the recorded start by [timeLimitMinutes].
  final DateTime? dueAt;

  /// Homework only: how many times the student may hand the work in.
  /// Null (every homework written before this existed) means once, which
  /// is what those students were promised when they opened it.
  final int? maxAttempts;

  /// Exam only: once the student moves to the next question they cannot
  /// come back to this one. Null on an exam written before this existed
  /// still means no going back: that is what an exam is in the approved
  /// shapes, and the teacher can turn it off when editing.
  final bool? preventBack;

  /// Hand-ins allowed: homework may allow more than one, everything else
  /// is handed in once.
  int get effectiveMaxAttempts =>
      type == QuizType.homework ? (maxAttempts ?? 1) : 1;

  /// Whether solving runs one question at a time with no way back.
  bool get noBack => type == QuizType.exam && (preventBack ?? true);

  /// Whether solving runs one question at a time against a per-question
  /// clock, with the result of each question shown immediately.
  bool get perQuestion =>
      type == QuizType.quiz && (perQuestionSeconds ?? 0) > 0;
}

/// What the quiz editor loads: the quiz with its answer key merged in (for
/// exams and homework the key lives in a teacher-only subcollection), and
/// whether anybody has handed it in yet, which is what the editor warns
/// about before an edit.
class QuizForEdit {
  const QuizForEdit({required this.quiz, required this.hasSubmissions});

  final LectureQuiz quiz;
  final bool hasSubmissions;
}

/// The receipt for a handed-in assessment. [score] is only set for practice
/// quizzes, which are graded on the device and show the result immediately.
/// Exams and homework come back without a score and are graded by the teacher,
/// because their answer key never leaves the server.
class QuizSubmissionResult {
  const QuizSubmissionResult({
    required this.submissionId,
    required this.totalScore,
    this.score,
  });

  final String submissionId;
  final int totalScore;
  final int? score;
}
