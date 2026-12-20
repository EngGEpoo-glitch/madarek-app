import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/core/error/failures.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_repository.dart';
import 'package:madarek/features/admin/data/repositories/mock_admin_repository.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';
import 'package:madarek/shared/models/quiz_result.dart';
import 'package:madarek/shared/models/student_account.dart';
import 'package:madarek/shared/models/lecture.dart';

void main() {
  test('Lecture serializes to and from JSON', () {
    const lecture = Lecture(
      id: 'lecture-1',
      title: 'مقدمة في الأحياء',
      sequence: 2,
      previousLectureId: 'lecture-0',
    );

    expect(
      Lecture.fromJson(lecture.toJson()).toJson(),
      equals(lecture.toJson()),
    );
  });

  test('Student IDs map to the synthetic Firebase email format', () {
    expect(
      studentAuthEmail(' student-123 '),
      'student_student-123@madarek.com',
    );
  });

  test('Mock lecture repository returns mock lectures', () async {
    final result = await MockLectureRepository().getLectures();

    expect(result, isA<AppSuccess<List<Lecture>>>());
    expect(
      result.fold(
        onSuccess: (lectures) => lectures.length,
        onFailure: (failure) => fail(failure.message),
      ),
      3,
    );
  });

  test(
    'Mock auth repository resolves a mock user and reports invalid IDs',
    () async {
      final repository = MockAuthRepository();
      final validLogin = await repository.login('teacher-001', 'password');
      final invalidLogin = await repository.login('unknown', 'password');

      expect(validLogin, isA<AppSuccess>());
      expect(invalidLogin, isA<AppError>());
    },
  );

  test('A quiz result reports its grade only once it is scored', () {
    const ungraded = QuizResult(
      id: 'submission-1',
      quizId: 'quiz-1',
      lectureId: 'lecture-1',
      quizTitle: 'امتحان الوحدة الأولى',
      type: QuizType.exam,
      totalScore: 20,
    );
    const graded = QuizResult(
      id: 'submission-2',
      quizId: 'quiz-2',
      lectureId: 'lecture-1',
      quizTitle: 'كويز تدريبي',
      type: QuizType.quiz,
      totalScore: 10,
      score: 7,
    );

    expect(ungraded.isGraded, isFalse);
    expect(ungraded.ratio, isNull);
    expect(graded.isGraded, isTrue);
    expect(graded.ratio, 0.7);
  });

  test(
    'Password reset accepts an email address and refuses a student number',
    () async {
      final repository = MockAuthRepository();

      await expectLater(
        repository.sendPasswordResetEmail('teacher@example.com'),
        completes,
      );
      await expectLater(
        repository.sendPasswordResetEmail('student-123'),
        throwsA(isA<AppFailure>()),
      );
    },
  );

  test(
    'Mock admin repository generates the exact count the admin chose',
    () async {
      final codes = await MockAdminRepository().generateCodes(
        teacherId: 'teacher-001',
        packageId: 'package-30',
        count: 50,
      );

      expect(codes, hasLength(50));
      expect(codes.toSet(), hasLength(50));
      expect(codes.every((code) => code.length == 8), isTrue);
    },
  );
}
