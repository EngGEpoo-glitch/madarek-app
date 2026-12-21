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
  };

  /// The question as students are allowed to see it: no answer key.
  Map<String, dynamic> toPublicJson() => {
    'id': id,
    'text': text,
    'type': type.name,
    'options': options,
    'points': points,
    if (hasImage) 'imageDriveId': imageDriveId,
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
