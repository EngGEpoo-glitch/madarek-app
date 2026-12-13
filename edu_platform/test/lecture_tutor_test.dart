import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/chat/domain/lecture_context.dart';
import 'package:madarek/features/chat/presentation/pages/lecture_tutor_page.dart';
import 'package:madarek/shared/models/lecture.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';

const _lecture = Lecture(
  id: 'lecture-001',
  title: 'البناء الضوئي',
  teacherId: 'teacher-001',
  grade: 3,
  sequence: 2,
);

const _quiz = LectureQuiz(
  id: 'quiz-1',
  lectureId: 'lecture-001',
  teacherId: 'teacher-001',
  title: 'اختبار البناء الضوئي',
  type: QuizType.quiz,
  timeLimitMinutes: 10,
  randomizeQuestions: false,
  totalScore: 4,
  questions: [
    QuizQuestion(
      id: 'q1',
      text: 'أين تحدث عملية البناء الضوئي؟',
      type: QuizQuestionType.multipleChoice,
      options: ['في البلاستيدة الخضراء', 'في النواة'],
      correctAnswer: 'في البلاستيدة الخضراء',
      points: 2,
    ),
    QuizQuestion(
      id: 'q2',
      text: 'اذكر ناتج البناء الضوئي.',
      type: QuizQuestionType.shortAnswer,
      options: [],
      correctAnswer: 'الجلوكوز والأكسجين',
      points: 2,
    ),
  ],
);

Widget _page() => ProviderScope(
  child: MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: const LectureTutorPage(lectureId: 'lecture-001'),
  ),
);

void main() {
  group('what the tutor is given', () {
    test('the lecture title and its questions, with their choices', () {
      final context = buildLectureContext(
        lecture: _lecture,
        quizzes: const [_quiz],
      );

      expect(context, contains('البناء الضوئي'));
      expect(context, contains('الصف: 3'));
      expect(context, contains('أين تحدث عملية البناء الضوئي؟'));
      expect(context, contains('في البلاستيدة الخضراء / في النواة'));
      expect(context, contains('اذكر ناتج البناء الضوئي.'));
    });

    test('never the answer key', () {
      final context = buildLectureContext(
        lecture: _lecture,
        quizzes: const [_quiz],
      );

      expect(context, isNot(contains('الجلوكوز والأكسجين')));
    });

    test('says so when the lecture has no questions yet', () {
      final context = buildLectureContext(lecture: _lecture, quizzes: const []);

      expect(context, contains('لا توجد أسئلة منشورة'));
      expect(context, contains('البناء الضوئي'));
    });

    test('stops at the question cap instead of growing without end', () {
      final many = [
        LectureQuiz(
          id: 'quiz-many',
          lectureId: 'lecture-001',
          teacherId: 'teacher-001',
          title: 'أسئلة كثيرة',
          type: QuizType.quiz,
          timeLimitMinutes: 0,
          randomizeQuestions: false,
          totalScore: 0,
          questions: List.generate(
            100,
            (index) => QuizQuestion(
              id: 'q$index',
              text: 'سؤال رقم $index',
              type: QuizQuestionType.shortAnswer,
              options: const [],
              correctAnswer: '',
              points: 1,
            ),
          ),
        ),
      ];

      final context = buildLectureContext(
        lecture: _lecture,
        quizzes: many,
        maxQuestions: 5,
      );

      expect(context, contains('سؤال رقم 4'));
      expect(context, isNot(contains('سؤال رقم 5')));
    });

    test('the instruction tells the tutor to say when it does not know', () {
      final prompt = lectureTutorSystemPrompt(
        buildLectureContext(lecture: _lecture, quizzes: const [_quiz]),
      );

      expect(prompt, contains('محتوى المحاضرة:'));
      expect(prompt, contains('لا تخترع إجابة'));
      expect(prompt, contains('البناء الضوئي'));
    });
  });

  group('the tutor screen', () {
    testWidgets('says it is unavailable instead of opening a chat', (
      tester,
    ) async {
      await tester.pumpWidget(_page());
      await tester.pumpAndSettle();

      // The screen is still there, so the button that opens it leads
      // somewhere that explains itself, but it does not pretend to answer.
      expect(find.text('غير متاح'), findsOneWidget);
      expect(find.text('اسأل المدرس الذكي'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });
  });
}
