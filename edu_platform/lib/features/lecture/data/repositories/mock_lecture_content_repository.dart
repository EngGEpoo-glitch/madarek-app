import '../../../../shared/models/lecture.dart';
import '../../../../shared/models/lecture_file.dart';
import '../../../../shared/models/lecture_progress.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../../../../shared/models/quiz_result.dart';
import '../../domain/repositories/lecture_content_repository.dart';

class MockLectureContentRepository implements LectureContentRepository {
  @override
  Future<List<int>> getAllowedGradesForTeacher() async => [3];

  @override
  Future<Lecture> createLecture({
    required String title,
    required int grade,
  }) async => Lecture(id: 'lecture-new', title: title, grade: grade);

  @override
  Future<Lecture> getLecture(String lectureId) async => Lecture(
    id: lectureId,
    title: 'مقدمة في الأحياء',
    teacherId: 'teacher-001',
    grade: 3,
    sequence: 1,
    videoUrl: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
  );

  @override
  Future<void> deleteLecture(String lectureId) async {}

  @override
  Future<void> deleteQuiz(String quizId) async {}

  @override
  Future<void> saveVideoUrl(String lectureId, String videoUrl) async {}

  @override
  Future<void> updateLecture({
    required String lectureId,
    required String title,
    required String videoUrl,
  }) async {}

  @override
  Future<void> addFileLink({
    required String lectureId,
    required String name,
    required String url,
  }) async {}

  @override
  @override
  Future<void> updateFileLink({
    required String lectureId,
    required String fileId,
    required String name,
    required String url,
  }) async {}

  @override
  Future<void> deleteFileLink({
    required String lectureId,
    required String fileId,
  }) async {}

  @override
  Future<List<LectureFile>> getFiles(String lectureId) async => const [];

  @override
  Future<List<LectureQuiz>> getQuizzes(String lectureId) async => const [];

  @override
  Future<LectureQuiz> getQuiz(String quizId) async => LectureQuiz(
    id: quizId,
    lectureId: 'lecture-001',
    teacherId: 'teacher-001',
    title: 'اختبار تجريبي',
    type: QuizType.quiz,
    timeLimitMinutes: 10,
    randomizeQuestions: false,
    totalScore: 2,
    questions: const [
      QuizQuestion(
        id: 'q1',
        text: 'مثال: 1 + 1 = ؟',
        type: QuizQuestionType.multipleChoice,
        options: ['1', '2'],
        correctAnswer: '2',
        points: 2,
      ),
    ],
  );

  @override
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
  }) async => LectureQuiz(
    id: 'quiz-001',
    lectureId: lectureId,
    teacherId: 'teacher-001',
    title: title,
    type: type,
    timeLimitMinutes: timeLimitMinutes,
    randomizeQuestions: randomizeQuestions,
    totalScore: questions.fold<int>(
      0,
      (sum, question) => sum + question.points,
    ),
    questions: questions,
    perQuestionSeconds: perQuestionSeconds,
    dueAt: dueAt,
    maxAttempts: maxAttempts,
    preventBack: preventBack,
  );

  @override
  @override
  Future<QuizForEdit> getQuizForEdit(String quizId) async =>
      QuizForEdit(quiz: await getQuiz(quizId), hasSubmissions: false);

  @override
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
  }) async => LectureQuiz(
    id: quizId,
    lectureId: 'lecture-001',
    teacherId: 'teacher-001',
    title: title,
    type: QuizType.quiz,
    timeLimitMinutes: timeLimitMinutes,
    randomizeQuestions: randomizeQuestions,
    totalScore: questions.fold<int>(
      0,
      (sum, question) => sum + question.points,
    ),
    questions: questions,
    version: 2,
    perQuestionSeconds: perQuestionSeconds,
    dueAt: dueAt,
    maxAttempts: maxAttempts,
    preventBack: preventBack,
  );

  @override
  Future<QuizSubmissionResult> submitQuiz({
    required String quizId,
    required Map<String, String> answers,
    String? attemptId,
  }) async => const QuizSubmissionResult(
    submissionId: 'mock-submission',
    totalScore: 2,
    score: 2,
  );

  @override
  Future<List<QuizResult>> getStudentQuizResults() async => const [];

  @override
  Future<Set<String>> getPassedQuizGateLectureIds() async => const {};

  @override
  Future<Map<String, LectureProgress>> getStudentProgress() async => const {};

  @override
  Future<void> saveStudentProgress({
    required String lectureId,
    required int lastPositionSeconds,
    required int durationSeconds,
    required double watchedPercent,
    required List<int> watchedIntervals,
  }) async {}

  @override
  Future<void> askTeacher({
    required String lectureId,
    required String question,
  }) async {}
}
