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

  Future<List<LectureFile>> getFiles(String lectureId);

  /// Saves a link to material the teacher keeps elsewhere, so nothing is
  /// uploaded and Storage is not involved.
  Future<void> addFileLink({
    required String lectureId,
    required String name,
    required String url,
  });

  Future<LectureFile> uploadPdf({
    required String lectureId,
    required String filePath,
    required String fileName,
  });

  Future<String> downloadPdf(LectureFile lectureFile);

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

  Future<QuizSubmissionResult> submitQuiz({
    required String quizId,
    required Map<String, String> answers,
    String? attemptId,
  });

  /// Every assessment the signed-in student has handed in, newest first.
  Future<List<QuizResult>> getStudentQuizResults();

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
