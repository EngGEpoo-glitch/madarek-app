import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/error/failures.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/chat/presentation/pages/chat_bot_page.dart';
import 'package:madarek/features/support/data/repositories/mock_support_repository.dart';
import 'package:madarek/features/support/domain/models/support_report.dart';
import 'package:madarek/features/support/presentation/pages/my_reports_page.dart';
import 'package:madarek/features/support/presentation/pages/support_queue_page.dart';
import 'package:madarek/features/support/presentation/providers/support_providers.dart';
import 'package:madarek/shared/models/app_user.dart';

SupportReport _report({
  String id = 'report-1',
  String summary = 'الفيديو لا يفتح',
  SupportStatus status = SupportStatus.newReport,
  List<SupportMessage> transcript = const [],
  String studentName = 'سارة أحمد',
  String raisedByName = 'سارة أحمد',
}) => SupportReport(
  id: id,
  summary: summary,
  transcript: transcript,
  status: status,
  studentId: 'student-1',
  studentName: studentName,
  teacherId: 'teacher-1',
  raisedByUid: 'uid-1',
  raisedByName: raisedByName,
  createdAt: DateTime(2026, 12, 6, 16, 20),
);

Widget _queue(MockSupportRepository repository) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(MockAuthRepository()),
    supportRepositoryProvider.overrideWithValue(repository),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: const SupportQueuePage(role: UserRole.teacher),
  ),
);

Widget _supportChat(MockSupportRepository repository) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(MockAuthRepository()),
    supportRepositoryProvider.overrideWithValue(repository),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: const ChatBotPage(
      chatTitle: 'الدعم الفني',
      systemPrompt: 'أنت مساعد دعم فني.',
      enableEscalation: true,
    ),
  ),
);

Widget _myReports(MockSupportRepository repository) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(MockAuthRepository()),
    supportRepositoryProvider.overrideWithValue(repository),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: const MyReportsPage(),
  ),
);

void main() {
  test('the status label is Arabic and reads the stored value back', () {
    expect(supportStatusLabel(SupportStatus.newReport), 'جديد');
    expect(supportStatusLabel(SupportStatus.open), 'قيد المعالجة');
    expect(supportStatusLabel(SupportStatus.closed), 'تم');
    expect(supportStatusFromString('open'), SupportStatus.open);
    expect(supportStatusFromString('closed'), SupportStatus.closed);
    expect(supportStatusFromString('new'), SupportStatus.newReport);
    expect(supportStatusFromString(null), SupportStatus.newReport);
  });

  test('a report about no particular student says so', () {
    const report = SupportReport(
      id: 'r1',
      summary: 'التطبيق يغلق عند التسجيل',
      transcript: [],
      status: SupportStatus.newReport,
    );
    expect(report.concernsStudent, isFalse);
    expect(report.subjectLine, 'مشكلة عامة في التطبيق');
  });

  testWidgets('the queue shows who reported and what about', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _queue(
        MockSupportRepository(
          reports: [
            _report(
              transcript: const [
                SupportMessage(fromUser: true, text: 'الفيديو لا يفتح'),
                SupportMessage(fromUser: false, text: 'جرّب إعادة التحميل.'),
              ],
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('بلاغات الدعم الفني (1)'), findsOneWidget);
    expect(find.text('جديد (1)'), findsOneWidget);
    expect(find.text('سارة أحمد'), findsOneWidget);
    expect(find.text('الفيديو لا يفتح'), findsOneWidget);
    expect(find.text('جديد'), findsOneWidget);
  });

  testWidgets('opening a report shows the conversation behind it', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _queue(
        MockSupportRepository(
          reports: [
            _report(
              transcript: const [
                SupportMessage(fromUser: true, text: 'الفيديو لا يفتح'),
                SupportMessage(fromUser: false, text: 'جرّب إعادة التحميل.'),
              ],
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('جرّب إعادة التحميل.'), findsNothing);

    await tester.tap(find.text('سارة أحمد'));
    await tester.pumpAndSettle();

    expect(find.text('جرّب إعادة التحميل.'), findsOneWidget);
    expect(find.text('الطالب'), findsOneWidget);
    expect(find.text('المساعد'), findsOneWidget);
  });

  testWidgets('starting work moves the report to in progress', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final repository = MockSupportRepository(reports: [_report()]);
    await tester.pumpWidget(_queue(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.text('سارة أحمد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بدء المعالجة'));
    await tester.pumpAndSettle();

    final reports = await repository.getReports();
    expect(reports.single.status, SupportStatus.open);
    expect(find.text('قيد المعالجة (1)'), findsOneWidget);
    expect(find.text('تم تحديث حالة البلاغ.'), findsOneWidget);
  });

  testWidgets('closing a report marks it done', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final repository = MockSupportRepository(
      reports: [_report(status: SupportStatus.open)],
    );
    await tester.pumpWidget(_queue(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.text('سارة أحمد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إغلاق البلاغ'));
    await tester.pumpAndSettle();

    final reports = await repository.getReports();
    expect(reports.single.status, SupportStatus.closed);
    expect(find.text('تم (1)'), findsOneWidget);
    expect(find.text('تم إغلاق البلاغ.'), findsOneWidget);
  });

  testWidgets('an empty queue says so', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_queue(MockSupportRepository()));
    await tester.pumpAndSettle();

    expect(find.text('لا توجد بلاغات'), findsOneWidget);
  });

  testWidgets('the support chat files the conversation for the team', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final repository = MockSupportRepository(studentName: 'سارة أحمد');
    await tester.pumpWidget(_supportChat(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.text('إبلاغ الفريق'));
    await tester.pumpAndSettle();

    expect(find.text('سيصل البلاغ لفريق مدارك مع آخر رسائل هذه المحادثة.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'الامتحان لا يفتح عندي');
    await tester.pumpAndSettle();
    await tester.tap(find.text('إرسال البلاغ'));
    await tester.pumpAndSettle();

    expect(repository.filed, 1);
    final filed = (await repository.getReports()).single;
    expect(filed.summary, 'الامتحان لا يفتح عندي');
    expect(filed.status, SupportStatus.newReport);
    expect(filed.studentName, 'سارة أحمد');
    expect(filed.transcript, isNotEmpty);
    expect(find.text('تم إرسال البلاغ للفريق. سنتابع المشكلة من جهتنا.'), findsOneWidget);
  });

  testWidgets('a report that fails to send says so and files nothing', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final repository = MockSupportRepository(
      failWith: const AppFailure('تعذر إرسال البلاغ للفريق.'),
    );
    await tester.pumpWidget(_supportChat(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.text('إبلاغ الفريق'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'مشكلة');
    await tester.pumpAndSettle();
    await tester.tap(find.text('إرسال البلاغ'));
    await tester.pumpAndSettle();

    expect(repository.filed, 0);
    expect(find.text('تعذر إرسال البلاغ للفريق.'), findsOneWidget);
  });

  testWidgets('the tutor chat has no escalation action', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(MockAuthRepository()),
          supportRepositoryProvider.overrideWithValue(MockSupportRepository()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const ChatBotPage(
            chatTitle: 'اسأل المدرس الذكي',
            systemPrompt: 'أنت مدرس خبير.',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('إبلاغ الفريق'), findsNothing);
  });

  testWidgets('a student sees their own reports and where they stand', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _myReports(
        MockSupportRepository(
          reports: [
            _report(summary: 'الفيديو لا يفتح'),
            _report(
              id: 'report-2',
              summary: 'الامتحان لا يفتح',
              status: SupportStatus.closed,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('بلاغاتي (2)'), findsOneWidget);
    expect(find.text('الفيديو لا يفتح'), findsOneWidget);
    expect(find.text('جديد'), findsOneWidget);
    expect(find.text('تم'), findsOneWidget);
    expect(find.text('بدء المعالجة'), findsNothing);
  });

  testWidgets('a student with no reports is told where to file one', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_myReports(MockSupportRepository()));
    await tester.pumpAndSettle();

    expect(find.text('لا توجد بلاغات'), findsOneWidget);
    expect(
      find.textContaining('أبلغ الفريق من محادثة الدعم الفني'),
      findsOneWidget,
    );
  });
}
