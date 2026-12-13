import '../../../../core/error/failures.dart';
import '../../../../shared/models/grading_submission.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../../domain/repositories/grading_repository.dart';

/// In-memory grading with the same rules as Firestore, so widget tests and mock
/// mode walk the same flow: marks in, total computed, submission graded.
class MockGradingRepository implements GradingRepository {
  MockGradingRepository({List<GradingSubmission>? submissions})
    : _submissions = {
        for (final submission in submissions ?? _demoSubmissions)
          submission.id: submission,
      };

  final Map<String, GradingSubmission> _submissions;

  static final List<GradingSubmission> _demoSubmissions = [
    GradingSubmission(
      id: 'grading-sub-1',
      quizId: 'quiz-biology-1',
      lectureId: 'lecture-001',
      studentId: 'student-001',
      studentName: 'سارة أحمد',
      quizTitle: 'امتحان الوحدة الأولى',
      type: QuizType.exam,
      totalScore: 7,
      submittedAt: DateTime(2026, 12, 5, 10, 30),
      answers: const {
        'q1': 'الخلايا',
        'q2': 'التنفس الخلوي',
        'q3': 'يقوم بامتصاص الطاقة الضوئية',
      },
      questions: const [
        QuizQuestion(
          id: 'q1',
          text: 'ما الوحدة الأساسية لبناء جسم الكائن الحي؟',
          type: QuizQuestionType.multipleChoice,
          options: ['الخلايا', 'الأنسجة', 'الأعضاء'],
          correctAnswer: 'الخلايا',
          points: 2,
        ),
        QuizQuestion(
          id: 'q2',
          text: 'ما العملية التي تنتج فيها النباتات غذاءها؟',
          type: QuizQuestionType.multipleChoice,
          options: ['البناء الضوئي', 'التنفس الخلوي', 'النتح'],
          correctAnswer: 'البناء الضوئي',
          points: 2,
        ),
        QuizQuestion(
          id: 'q3',
          text: 'اشرح دور الكلوروفيل في ورقة النبات.',
          type: QuizQuestionType.shortAnswer,
          options: [],
          correctAnswer: 'يمتص الضوء',
          points: 3,
        ),
      ],
    ),
    GradingSubmission(
      id: 'grading-sub-2',
      quizId: 'quiz-biology-2',
      lectureId: 'lecture-002',
      studentId: 'student-002',
      studentName: 'محمد علي',
      quizTitle: 'واجب الدرس الثاني',
      type: QuizType.homework,
      totalScore: 3,
      submittedAt: DateTime(2026, 12, 4, 18, 5),
      answers: const {'q1': 'نعم', 'q2': 'سكر الجلوكوز'},
      questions: const [
        QuizQuestion(
          id: 'q1',
          text: 'هل تحتاج عملية البناء الضوئي إلى ضوء؟',
          type: QuizQuestionType.shortAnswer,
          options: [],
          correctAnswer: 'نعم',
          points: 1,
        ),
        QuizQuestion(
          id: 'q2',
          text: 'ما السكر الناتج عن البناء الضوئي؟',
          type: QuizQuestionType.shortAnswer,
          options: [],
          correctAnswer: 'الجلوكوز',
          points: 2,
        ),
      ],
    ),
    GradingSubmission(
      id: 'grading-sub-3',
      quizId: 'quiz-biology-3',
      lectureId: 'lecture-001',
      studentId: 'student-003',
      studentName: 'يوسف حسن',
      quizTitle: 'امتحان نصف الفصل',
      type: QuizType.exam,
      totalScore: 6,
      submittedAt: DateTime(2026, 12, 3, 9, 0),
      score: 4,
      gradedAt: DateTime(2026, 12, 4, 11, 20),
      answers: const {'q1': 'الخلايا', 'q2': 'البناء الضوئي'},
      questionScores: const {'q1': 2, 'q2': 2},
      questions: const [
        QuizQuestion(
          id: 'q1',
          text: 'ما الوحدة الأساسية لبناء جسم الكائن الحي؟',
          type: QuizQuestionType.multipleChoice,
          options: ['الخلايا', 'الأنسجة'],
          correctAnswer: 'الخلايا',
          points: 2,
        ),
        QuizQuestion(
          id: 'q2',
          text: 'ما العملية التي تنتج فيها النباتات غذاءها؟',
          type: QuizQuestionType.multipleChoice,
          options: ['البناء الضوئي', 'التنفس الخلوي'],
          correctAnswer: 'البناء الضوئي',
          points: 4,
        ),
      ],
    ),
  ];

  @override
  Future<GradingQueuePage> getSubmissionsToGrade({
    int pageSize = GradingRepository.pageSize,
    String? cursor,
  }) async {
    final submissions = _submissions.values.toList();
    submissions.sort((left, right) {
      if (left.isGraded != right.isGraded) return left.isGraded ? 1 : -1;
      final leftDate = left.submittedAt;
      final rightDate = right.submittedAt;
      if (leftDate == null && rightDate == null) return 0;
      if (leftDate == null) return 1;
      if (rightDate == null) return -1;
      return rightDate.compareTo(leftDate);
    });
    final start = cursor == null
        ? 0
        : submissions.indexWhere((submission) => submission.id == cursor) + 1;
    final from = start < 0 ? submissions.length : start;
    final slice = submissions.skip(from).take(pageSize).toList();
    return GradingQueuePage(
      submissions: slice,
      hasMore: from + slice.length < submissions.length,
      cursor: slice.isEmpty ? cursor : slice.last.id,
    );
  }

  @override
  Future<List<GradingSubmission>> getStudentSubmissions(
    String studentId,
  ) async => _submissions.values
      .where((submission) => submission.studentId == studentId)
      .toList(growable: false);

  @override
  Future<GradingSubmission> getSubmission(String submissionId) async {
    final submission = _submissions[submissionId];
    if (submission == null) throw const AppFailure('هذا التسليم غير موجود.');
    return submission;
  }

  @override
  Future<void> saveGrades({
    required String submissionId,
    required Map<String, int> questionScores,
  }) async {
    final submission = _submissions[submissionId];
    if (submission == null) throw const AppFailure('هذا التسليم غير موجود.');
    final score = questionScores.values.fold<int>(
      0,
      (total, mark) => total + mark,
    );
    if (questionScores.values.any((mark) => mark < 0) ||
        score > submission.totalScore) {
      throw const AppFailure('مجموع الدرجات خارج حدود الاختبار.');
    }
    _submissions[submissionId] = submission.copyWith(
      questionScores: Map.unmodifiable(questionScores),
      score: score,
      gradedAt: DateTime.now(),
    );
  }
}
