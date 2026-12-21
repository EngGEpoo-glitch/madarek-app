import '../../../../shared/models/lecture.dart';
import '../../../../shared/models/lecture_file.dart';
import '../../../../shared/models/lecture_progress.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../../../../shared/models/quiz_result.dart';

abstract interface class LectureContentRepository {
  Future<List<int>> getAllowedGradesForTeacher();

  Future<Lecture> createLecture({required String title, required int grade});

  Future<Lecture> getLecture(String lectureId);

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

  Future<LectureQuiz> createQuiz({
    required String lectureId,
    required String title,
    required QuizType type,
    required int timeLimitMinutes,
    required bool randomizeQuestions,
    required List<QuizQuestion> questions,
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
  Future<LectureQuiz> updateQuiz({
    required String quizId,
    required String title,
    required int timeLimitMinutes,
    required bool randomizeQuestions,
    required List<QuizQuestion> questions,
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

  Future<void> saveStudentProgress({
    required String lectureId,
    required int lastPositionSeconds,
    required int durationSeconds,
  });

  Future<void> askTeacher({
    required String lectureId,
    required String question,
  });
}
