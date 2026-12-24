import '../../../../shared/models/lecture.dart';
import '../../../../shared/models/lecture_file.dart';
import '../../../../shared/models/lecture_progress.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../../../../shared/models/quiz_result.dart';

abstract interface class LectureContentRepository {
  Future<List<int>> getAllowedGradesForTeacher();

  Future<Lecture> createLecture({required String title, required int grade});

  Future<Lecture> getLecture(String lectureId);

  /// Deletes a lecture the signed-in teacher owns, with everything that
  /// hangs off it: its quizzes and their results, its files, its questions,
  /// its attendance records, and every student's progress in it. The
  /// lectures after it are re-linked so their gate answers to the previous
  /// surviving lecture. XP awards are never touched: points a student
  /// already earned stay earned. The rules refuse this for anyone but the
  /// owning teacher (and the admin).
  Future<void> deleteLecture(String lectureId);

  /// Deletes a quiz the signed-in teacher owns, with every student's result
  /// in it. If it was the lecture's last quiz, the lecture stops gating the
  /// next one on a quiz that no longer exists. XP awards stay.
  Future<void> deleteQuiz(String quizId);

  Future<void> saveVideoUrl(String lectureId, String videoUrl);

  /// The owning teacher renames the lecture and replaces (or clears) its
  /// video link. The grade is not a parameter on purpose: the students, the
  /// sequence chain and the gates are all keyed to it, so it never moves.
  Future<void> updateLecture({
    required String lectureId,
    required String title,
    required String videoUrl,
  });

  Future<List<LectureFile>> getFiles(String lectureId);

  /// Saves a link to material the teacher keeps elsewhere, so nothing is
  /// uploaded and Storage is not involved.
  Future<void> addFileLink({
    required String lectureId,
    required String name,
    required String url,
  });

  /// The owning teacher renames a file link or points it somewhere else.
  Future<void> updateFileLink({
    required String lectureId,
    required String fileId,
    required String name,
    required String url,
  });

  /// The owning teacher removes a file link from the lecture.
  Future<void> deleteFileLink({
    required String lectureId,
    required String fileId,
  });

  Future<List<LectureQuiz>> getQuizzes(String lectureId);

  Future<LectureQuiz> getQuiz(String quizId);

  /// The type decides which of the extra fields mean anything:
  /// [perQuestionSeconds] for a quiz, [dueAt] and [maxAttempts] for
  /// homework, [preventBack] for an exam. The others are ignored, and the
  /// rules refuse them on the wrong type.
  Future<LectureQuiz> createQuiz({
    required String lectureId,
    required String title,
    required QuizType type,
    required int timeLimitMinutes,
    required bool randomizeQuestions,
    required List<QuizQuestion> questions,
    int? perQuestionSeconds,
    DateTime? dueAt,
    int? maxAttempts,
    bool? preventBack,
  });

  /// The quiz as its owning teacher edits it: answer key merged in, plus
  /// whether students have already handed it in.
  Future<QuizForEdit> getQuizForEdit(String quizId);

  /// The owning teacher edits the title, the time limit, the shuffling and
  /// the questions (text, options, correct answers and points). The type,
  /// the lecture and the grade never move. The previous version is archived
  /// in the same write, so submissions already handed in keep the questions,
  /// total, score and >70% gate they earned; the edit applies to students
  /// who have not handed in yet.
  /// The type's own fields ride along with the edit: a null [dueAt] on
  /// homework clears the deadline, a null [perQuestionSeconds] on a quiz
  /// returns it to the whole-quiz clock, a null [maxAttempts] returns
  /// homework to a single hand-in.
  Future<LectureQuiz> updateQuiz({
    required String quizId,
    required String title,
    required int timeLimitMinutes,
    required bool randomizeQuestions,
    required List<QuizQuestion> questions,
    int? perQuestionSeconds,
    DateTime? dueAt,
    int? maxAttempts,
    bool? preventBack,
  });

  Future<QuizSubmissionResult> submitQuiz({
    required String quizId,
    required Map<String, String> answers,
    String? attemptId,
  });

  /// Every assessment the signed-in student has handed in, newest first.
  Future<List<QuizResult>> getStudentQuizResults();

  /// Lecture ids whose quiz gate the student passed with more than 70%.
  Future<Set<String>> getPassedQuizGateLectureIds();

  Future<Map<String, LectureProgress>> getStudentProgress();

  /// Saves the resume point and the real watched credit together.
  /// [lastPositionSeconds] is only where playback stopped (it may move
  /// backwards); [watchedPercent] and [watchedIntervals] are the played
  /// stretches behind the gates, and they only ever grow.
  Future<void> saveStudentProgress({
    required String lectureId,
    required int lastPositionSeconds,
    required int durationSeconds,
    required double watchedPercent,
    required List<int> watchedIntervals,
  });

  Future<void> askTeacher({
    required String lectureId,
    required String question,
  });
}
