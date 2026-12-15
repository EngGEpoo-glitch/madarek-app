import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/providers/auth_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/grading/data/repositories/mock_grading_repository.dart';
import 'package:madarek/features/grading/presentation/providers/grading_providers.dart';
import 'package:madarek/features/reports/data/repositories/mock_parent_reports_repository.dart';
import 'package:madarek/features/reports/presentation/pages/parent_reports_page.dart';
import 'package:madarek/features/reports/presentation/providers/parent_reports_providers.dart';
import 'package:madarek/shared/models/app_user.dart';
import 'package:madarek/shared/models/grading_submission.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';
import 'package:madarek/shared/models/parent_report.dart';
import 'package:madarek/shared/utils/parent_phone.dart';

GradingSubmission _result({
  String title = 'امتحان الوحدة الأولى',
  QuizType type = QuizType.exam,
  int totalScore = 7,
  int? score,
  DateTime? submittedAt,
}) => GradingSubmission(
  id: 'submission-$title',
  quizId: 'quiz-1',
  lectureId: 'lecture-1',
  studentId: 'student-001',
  studentName: 'سارة أحمد',
  quizTitle: title,
  type: type,
  totalScore: totalScore,
  questions: const [],
  answers: const {},
  score: score,
  submittedAt: submittedAt ?? DateTime(2026, 12, 5, 10, 30),
);

Widget _page({
  required MockGradingRepository grading,
  required List<Uri> launched,
  String? teacherName,
  List<ParentReportStudent>? students,
}) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(MockAuthRepository()),
    if (teacherName != null)
      authControllerProvider.overrideWith(
        (ref) => AuthController(MockAuthRepository())
          ..syncUser(
            AppUser(
              id: 'teacher-001',
              name: teacherName,
              role: UserRole.teacher,
            ),
          ),
      ),
    gradingRepositoryProvider.overrideWithValue(grading),
    parentReportsRepositoryProvider.overrideWithValue(
      MockParentReportsRepository(students: students),
    ),
    externalLauncherProvider.overrideWithValue((uri) async {
      launched.add(uri);
      return true;
    }),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: const ParentReportsPage(),
  ),
);

void main() {
  group('the parent phone', () {
    test('a local Egyptian number becomes an international one', () {
      expect(normalizeParentPhone('01001234567'), '201001234567');
    });

    test('spaces, dashes and a plus are ignored', () {
      expect(normalizeParentPhone('+20 100-765-4321'), '201007654321');
      expect(normalizeParentPhone('(010) 0123 4567'), '201001234567');
    });

    test('a 00 prefix becomes an international number', () {
      expect(normalizeParentPhone('00201007654321'), '201007654321');
    });

    test('a number already in international form is kept', () {
      expect(normalizeParentPhone('201007654321'), '201007654321');
    });

    test('a local number written without its leading zero is fixed', () {
      expect(normalizeParentPhone('1001234567'), '201001234567');
    });

    test('another country is kept when it looks like a full number', () {
      expect(normalizeParentPhone('971501234567'), '971501234567');
    });

    test('a missing number has nothing to send to', () {
      expect(normalizeParentPhone(null), isNull);
      expect(normalizeParentPhone(''), isNull);
      expect(normalizeParentPhone('   '), isNull);
    });

    test('a malformed number is refused', () {
      expect(normalizeParentPhone('0100'), isNull);
      expect(normalizeParentPhone('0100123456'), isNull);
      expect(normalizeParentPhone('abc'), isNull);
      expect(normalizeParentPhone('1234567890123456'), isNull);
    });
  });

  group('the report message', () {
    test('lists each assessment with its mark', () {
      final report = ParentReport(
        studentName: 'سارة أحمد',
        grade: 3,
        results: [
          _result(score: 4),
          _result(title: 'واجب الدرس الثاني', type: QuizType.homework, totalScore: 3),
        ],
      );

      final text = report.text;
      expect(text, contains('تقرير درجات الطالب: سارة أحمد'));
      expect(text, contains('الصف 3'));
      expect(text, contains('امتحان الوحدة الأولى (امتحان): 4 من 7'));
      expect(text, contains('واجب الدرس الثاني (واجب): قيد التصحيح'));
      expect(text, contains('المجموع في الاختبارات المصححة: 4 من 7'));
      expect(text, contains('ما زال هناك اختبار واحد قيد التصحيح.'));
      expect(text, contains('شكرًا لتعاونكم.'));
      // A slash between two numbers reads the wrong way round in Arabic, so
      // the message never uses one for a mark.
      expect(text, isNot(contains('4 / 7')));
    });

    test('drops the pending line when everything is graded', () {
      final report = ParentReport(
        studentName: 'سارة أحمد',
        grade: 3,
        results: [_result(score: 7)],
      );
      expect(report.text, isNot(contains('قيد التصحيح')));
    });

    test('says so when there is nothing yet', () {
      final report = ParentReport(
        studentName: 'سارة أحمد',
        grade: 3,
        results: const [],
      );
      expect(report.text, contains('لا توجد نتائج مسجّلة حتى الآن.'));
    });

    test('lists at most ten assessments and counts the rest', () {
      final report = ParentReport(
        studentName: 'سارة أحمد',
        grade: 3,
        results: [
          for (var index = 0; index < 12; index++)
            _result(title: 'اختبار $index', score: 1, totalScore: 1),
        ],
      );
      final lines = report.text.split('\n');
      expect(lines.where((line) => line.contains(': 1 من 1')).length, 10);
      expect(report.text, contains('وهناك اختباران آخران في التطبيق.'));
    });

    test('a teacher with a name signs the report', () {
      final report = ParentReport(
        studentName: 'سارة أحمد',
        grade: 3,
        results: [_result(score: 4)],
        teacherName: 'د. محمد أحمد',
      );
      expect(report.text, endsWith('شكرًا لتعاونكم.\nد. محمد أحمد'));
    });

    test('a teacher without a name leaves no empty signature behind', () {
      final report = ParentReport(
        studentName: 'سارة أحمد',
        grade: 3,
        results: [_result(score: 4)],
        teacherName: '   ',
      );
      expect(report.text, endsWith('شكرًا لتعاونكم.'));
      expect(report.text.split('\n').last, 'شكرًا لتعاونكم.');
    });

    test('the link carries the message', () {
      final report = ParentReport(
        studentName: 'سارة أحمد',
        grade: 3,
        results: [_result(score: 4)],
      );
      final uri = report.whatsappUri('201001234567');
      expect(uri.host, 'wa.me');
      expect(uri.path, '/201001234567');
      expect(uri.queryParameters['text'], report.text);
    });
  });

  group('practice is training, not a result', () {
    test('a practice quiz is recognised as practice, an exam is not', () {
      expect(_result(type: QuizType.quiz).isPractice, isTrue);
      expect(_result(type: QuizType.exam).isPractice, isFalse);
      expect(_result(type: QuizType.homework).isPractice, isFalse);
    });

    test('a practice attempt never reaches the parent or the total', () {
      final report = ParentReport(
        studentName: 'سارة أحمد',
        grade: 3,
        results: [
          _result(title: 'امتحان الوحدة الأولى', score: 6, totalScore: 10),
          _result(
            title: 'كويز تدريبي',
            type: QuizType.quiz,
            score: 3,
            totalScore: 3,
          ),
        ],
      );

      expect(report.text, contains('امتحان الوحدة الأولى'));
      expect(report.text, isNot(contains('كويز تدريبي')));
      // 6 of 10, not 9 of 13.
      expect(report.text, contains('المجموع في الاختبارات المصححة: 6 من 10'));
      // And it is not counted as work still waiting to be graded either.
      expect(report.text, isNot(contains('قيد التصحيح')));
    });
  });

  group('a long class', () {
    testWidgets('opens with one page and loads the rest on request', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      // Sixty students, more than one page of fifty.
      final students = [
        for (var index = 1; index <= 60; index++)
          ParentReportStudent(
            id: 'student-${index.toString().padLeft(3, '0')}',
            name: 'طالب رقم $index',
            grade: 3,
            parentPhone: '01001234567',
          ),
      ];
      final launched = <Uri>[];
      await tester.pumpWidget(
        _page(
          grading: MockGradingRepository(),
          launched: launched,
          students: students,
        ),
      );
      await tester.pumpAndSettle();

      // The first page is on screen and the rest is not read yet.
      expect(find.text('طالب رقم 1'), findsOneWidget);
      expect(find.text('طالب رقم 60'), findsNothing);

      final list = find.byType(Scrollable).first;
      final more = find.byKey(const Key('load-more-students'));
      await tester.scrollUntilVisible(more, 400, scrollable: list);
      await tester.tap(more);
      await tester.pumpAndSettle();

      // The second page arrived, and there is nothing left to ask for.
      await tester.scrollUntilVisible(
        find.text('طالب رقم 60'),
        400,
        scrollable: list,
      );
      expect(find.text('طالب رقم 60'), findsOneWidget);
      expect(find.byKey(const Key('load-more-students')), findsNothing);
    });
  });

  group('the reports page', () {
    testWidgets('sends a student report and explains unusable numbers', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final grading = MockGradingRepository();
      await grading.saveGrades(
        submissionId: 'grading-sub-1',
        questionScores: const {'q1': 2, 'q2': 0, 'q3': 2},
      );
      final launched = <Uri>[];
      await tester.pumpWidget(_page(grading: grading, launched: launched));
      await tester.pumpAndSettle();

      expect(find.text('تقارير أولياء الأمور'), findsOneWidget);

      // A stored number that works.
      final valid = tester.widget<OutlinedButton>(
        find.byKey(const Key('whatsapp-student-001')),
      );
      expect(valid.onPressed, isNotNull);

      // No number at all.
      final missing = tester.widget<OutlinedButton>(
        find.byKey(const Key('whatsapp-student-003')),
      );
      expect(missing.onPressed, isNull);
      expect(
        find.text('لا يمكن إرسال التقرير: رقم ولي الأمر غير مسجل.'),
        findsOneWidget,
      );

      // A number that cannot become a link.
      final broken = tester.widget<OutlinedButton>(
        find.byKey(const Key('whatsapp-student-004')),
      );
      expect(broken.onPressed, isNull);
      expect(
        find.text('لا يمكن إرسال التقرير: رقم ولي الأمر غير صحيح (0100).'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('whatsapp-student-001')));
      await tester.pumpAndSettle();

      expect(launched, hasLength(1));
      final uri = launched.single;
      expect(uri.host, 'wa.me');
      expect(uri.path, '/201001234567');
      final text = uri.queryParameters['text']!;
      expect(text, contains('تقرير درجات الطالب: سارة أحمد'));
      expect(text, contains('امتحان الوحدة الأولى (امتحان): 4 من 7'));
    });

    testWidgets('the signed-in teacher signs the message', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final launched = <Uri>[];
      await tester.pumpWidget(
        _page(
          grading: MockGradingRepository(),
          launched: launched,
          teacherName: 'د. محمد أحمد',
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('whatsapp-student-001')));
      await tester.pumpAndSettle();

      expect(launched, hasLength(1));
      final text = launched.single.queryParameters['text']!;
      expect(text, endsWith('شكرًا لتعاونكم.\nد. محمد أحمد'));
    });

    testWidgets('a practice attempt is left out of the report it sends', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final launched = <Uri>[];
      await tester.pumpWidget(
        _page(
          grading: MockGradingRepository(
            submissions: [
              _result(title: 'امتحان الوحدة الأولى', score: 6, totalScore: 10),
              _result(
                title: 'كويز تدريبي',
                type: QuizType.quiz,
                score: 3,
                totalScore: 3,
              ),
            ],
          ),
          launched: launched,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('whatsapp-student-001')));
      await tester.pumpAndSettle();

      final text = launched.single.queryParameters['text']!;
      expect(text, contains('امتحان الوحدة الأولى'));
      expect(text, isNot(contains('كويز تدريبي')));
    });

    testWidgets('a student without a number never opens a link', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final launched = <Uri>[];
      await tester.pumpWidget(
        _page(grading: MockGradingRepository(), launched: launched),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('whatsapp-student-003')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('whatsapp-student-004')));
      await tester.pumpAndSettle();

      expect(launched, isEmpty);
    });
  });
}
