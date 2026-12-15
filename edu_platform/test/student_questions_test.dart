import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/providers/lecture_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/reports/presentation/providers/parent_reports_providers.dart';
import 'package:madarek/core/data/paged_result.dart';
import 'package:madarek/features/questions/domain/models/student_question.dart';
import 'package:madarek/features/questions/domain/repositories/questions_repository.dart';
import 'package:madarek/features/questions/presentation/pages/teacher_questions_page.dart';
import 'package:madarek/features/questions/presentation/providers/questions_providers.dart';

class _FakeQuestions implements QuestionsRepository {
  _FakeQuestions(this.questions);

  final List<StudentQuestion> questions;
  final answers = <String, String>{};

  @override
  Future<List<StudentQuestion>> teacherQuestions() async => questions;

  @override
  Future<PagedResult<StudentQuestion>> teacherQuestionsPage({
    StudentQuestion? after,
    int limit = 20,
  }) async => PagedResult<StudentQuestion>(
    items: List.unmodifiable(questions),
    hasMore: false,
  );

  @override
  Future<void> answer(String questionId, String answer) async {
    answers[questionId] = answer;
  }
}

Widget _host(QuestionsRepository repository) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(MockAuthRepository()),
    questionsRepositoryProvider.overrideWithValue(repository),
    lecturesProvider.overrideWith((ref) async => const []),
    teacherStudentsProvider.overrideWith((ref) async => const []),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: const TeacherQuestionsPage(),
  ),
);

StudentQuestion _question({
  String id = 'q1',
  String status = 'open',
  String? answer,
}) => StudentQuestion(
  id: id,
  lectureId: 'lecture-1',
  studentId: 'student-1',
  message: 'مش فاهم الجزء الثاني',
  status: status,
  answer: answer,
  createdAt: DateTime(2026, 12, 6, 10, 30),
);

void main() {
  test('a question document missing its fields is skipped, not fatal', () {
    expect(StudentQuestion.tryParse('q1', {'message': 'hi'}), isNull);
    expect(StudentQuestion.tryParse('q1', {'lectureId': 1}), isNull);
    final ok = StudentQuestion.tryParse('q2', {
      'lectureId': 'l1',
      'studentId': 's1',
      'message': 'سؤال',
      'status': 'open',
    });
    expect(ok?.isOpen, isTrue);
    expect(ok?.createdAt, isNull);
    expect(ok?.answer, isNull);
  });

  test('an answered question carries its answer and stops being open', () {
    final answered = StudentQuestion.tryParse('q3', {
      'lectureId': 'l1',
      'studentId': 's1',
      'message': 'سؤال',
      'status': 'answered',
      'answer': 'الشرح في الدقيقة 12',
    });
    expect(answered?.isOpen, isFalse);
    expect(answered?.answer, 'الشرح في الدقيقة 12');
  });

  testWidgets('the teacher sees the question and can answer it', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final repository = _FakeQuestions([_question()]);
    await tester.pumpWidget(_host(repository));
    await tester.pumpAndSettle();

    expect(find.text('أسئلة الطلاب'), findsOneWidget);
    expect(find.text('مش فاهم الجزء الثاني'), findsOneWidget);
    expect(find.textContaining('بانتظار الرد'), findsOneWidget);

    await tester.tap(find.text('رد'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'شوف الدقيقة 12');
    await tester.tap(find.text('إرسال الرد'));
    await tester.pumpAndSettle();

    expect(repository.answers['q1'], 'شوف الدقيقة 12');
  });

  testWidgets('an empty list says so instead of looking broken', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(_FakeQuestions([])));
    await tester.pumpAndSettle();

    expect(find.text('لا توجد أسئلة من الطلاب بعد'), findsOneWidget);
  });
}
