// Admin «المدرسين» expansion: teachers with their students, monthly
// renewal (one and all), a new code joining the teacher's package, and
// admin-only student export. Every person here is invented; no real
// student data enters a test, an export, or a golden.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/features/admin/data/repositories/mock_admin_teachers_repository.dart';
import 'package:madarek/features/admin/domain/models/admin_teacher_students.dart';
import 'package:madarek/features/admin/domain/models/subscription_package.dart';
import 'package:madarek/features/admin/domain/renewal_month.dart';
import 'package:madarek/features/admin/domain/student_export.dart';
import 'package:madarek/features/admin/presentation/pages/admin_teachers_page.dart';
import 'package:madarek/features/admin/presentation/providers/admin_providers.dart';
import 'package:madarek/features/admin/presentation/providers/admin_teachers_providers.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';

AdminStudentRow _student({
  String id = 's1',
  String status = 'active',
  DateTime? endsAt,
}) => AdminStudentRow(
  id: id,
  name: 'طالب $id',
  teacherId: 'teacher-001',
  grade: 3,
  parentPhone: '01000000000',
  status: status,
  subscriptionEndsAt: endsAt,
);

void main() {
  group('monthly renewal arithmetic', () {
    test('a running plan extends from its current end date', () {
      final student = _student(endsAt: DateTime(2027, 1, 15));
      expect(
        renewalTarget(student, DateTime(2026, 12, 20)),
        DateTime(2027, 2, 15),
      );
    });

    test('an ended plan extends a full month from today', () {
      final student = _student(endsAt: DateTime(2026, 12, 1));
      expect(
        renewalTarget(student, DateTime(2026, 12, 20)),
        DateTime(2027, 1, 20),
      );
    });

    test('month-end clamps instead of spilling into the next month', () {
      expect(addOneMonth(DateTime(2027, 1, 31)), DateTime(2027, 2, 28));
      expect(addOneMonth(DateTime(2028, 1, 31)), DateTime(2028, 2, 29));
      expect(addOneMonth(DateTime(2026, 12, 31)), DateTime(2027, 1, 31));
      expect(addOneMonth(DateTime(2027, 3, 31)), DateTime(2027, 4, 30));
    });

    test('no end date and archived students are left alone', () {
      final plan = planRenewal([
        _student(id: 'legacy'),
        _student(
          id: 'archived',
          status: 'archived',
          endsAt: DateTime(2027, 1, 1),
        ),
        _student(id: 'ok', endsAt: DateTime(2027, 1, 1)),
      ], DateTime(2026, 12, 20));
      expect(plan.moves.map((m) => m.studentId), ['ok']);
      expect(plan.skippedNoEndDate, 1);
      expect(plan.skippedNotActive, 1);
    });
  });

  group('bulk renewal identity', () {
    test('renewing all of a teacher moves only end dates: identity, sign-in, '
        'code and device stay, and no new code is created', () async {
      final repository = MockAdminTeachersRepository();
      final before = {
        for (final id in ['student-001', 'student-002', 'student-003'])
          id: Map.of(repository.debugIdentityOf(id)!),
      };

      final outcome = await repository.renewAllStudents(
        'teacher-001',
        now: DateTime(2026, 12, 20),
      );

      // student-001 was running (2027-01-15 -> +1 month from there),
      // student-002 had ended (2026-12-01 -> +1 month from today),
      // student-003 is archived and stays untouched.
      expect(outcome.renewed, 2);
      expect(outcome.skippedNotActive, 1);
      final students = await repository.getStudents('teacher-001');
      final byId = {for (final s in students) s.id: s};
      expect(byId['student-001']!.subscriptionEndsAt, DateTime(2027, 2, 15));
      expect(byId['student-002']!.subscriptionEndsAt, DateTime(2027, 1, 20));
      expect(byId['student-003']!.subscriptionEndsAt, DateTime(2027, 2, 1));

      for (final entry in before.entries) {
        expect(repository.debugIdentityOf(entry.key), entry.value);
      }
      expect(repository.createdCodes, isEmpty);
    });

    test('a legacy student with no end date is never shortened', () async {
      final repository = MockAdminTeachersRepository();
      final outcome = await repository.renewAllStudents(
        'teacher-002',
        now: DateTime(2026, 12, 20),
      );
      expect(outcome.renewed, 1);
      expect(outcome.skippedNoEndDate, 1);
      final students = await repository.getStudents('teacher-002');
      final legacy = students.singleWhere((s) => s.id == 'student-005');
      expect(legacy.subscriptionEndsAt, isNull);
    });
  });

  group('new code joins the teacher package', () {
    test(
      'first code needs a package once, later codes join it alone',
      () async {
        final repository = MockAdminTeachersRepository();
        // teacher-002 has no remembered package yet.
        await expectLater(
          repository.addCodeForTeacher('teacher-002'),
          throwsA(anything),
        );
        final first = await repository.addCodeForTeacher(
          'teacher-002',
          packageId: 'package-90',
        );
        expect(first.teacherId, 'teacher-002');
        expect(first.packageId, 'package-90');
        expect(first.packageName, 'باقة ترم');

        final second = await repository.addCodeForTeacher('teacher-002');
        expect(second.packageId, 'package-90');
        expect(second.code, isNot(first.code));
        expect(repository.createdCodes.length, 2);
      },
    );

    test(
      'a teacher with a package gets a code with no choice at all',
      () async {
        final repository = MockAdminTeachersRepository();
        final added = await repository.addCodeForTeacher('teacher-001');
        expect(added.packageId, 'package-30');
        expect(added.code.length, 8);
      },
    );
  });

  group('student export', () {
    final students = [
      ExportStudent(
        teacherName: 'د. محمد أحمد',
        row: AdminStudentRow(
          id: 'student-001',
          name: 'أحمد, "سامي"',
          teacherId: 'teacher-001',
          grade: 3,
          parentPhone: '01011111111',
          recoveryEmail: 'ahmed@example.com',
          status: 'active',
          subscriptionEndsAt: DateTime(2027, 1, 15),
        ),
      ),
      const ExportStudent(
        teacherName: 'أ. منى إبراهيم',
        row: AdminStudentRow(
          id: 'student-005',
          name: 'ليلى عمرو',
          teacherId: 'teacher-002',
          grade: 1,
          parentPhone: '',
          status: 'active',
        ),
      ),
    ];

    test('xlsx is a real workbook carrying the table, no code, no score', () {
      final bytes = buildStudentsXlsx(students);
      // ZIP local-header magic, and the sheet XML is stored readable.
      expect(bytes.sublist(0, 4), [0x50, 0x4B, 0x03, 0x04]);
      final text = utf8.decode(bytes, allowMalformed: true);
      expect(text, contains('xl/worksheets/sheet1.xml'));
      expect(text, contains('اسم الطالب'));
      expect(text, contains('تاريخ انتهاء الكود'));
      expect(text, contains('2027-01-15'));
      expect(text, contains('01011111111'));
      expect(text, isNot(contains('CODEstudent')));
      expect(text.toLowerCase(), isNot(contains('score')));
      expect(text, isNot(contains('درجة')));
    });

    test('students CSV has a BOM, quoted cells, and no formula cells', () {
      final bytes = buildStudentsCsv([
        ...students,
        const ExportStudent(
          teacherName: 'مدرس',
          row: AdminStudentRow(
            id: 'x',
            name: '=HYPERLINK("http://evil")',
            teacherId: 't',
            grade: 1,
            parentPhone: '010',
            status: 'active',
          ),
        ),
      ]);
      expect(bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
      final text = utf8.decode(bytes.sublist(3));
      expect(text, contains('"أحمد, ""سامي"""'));
      expect(text, contains("'=HYPERLINK"));
      expect(text, contains('2027-01-15'));
    });

    test('contacts CSV and vCard carry parent phones, skipping phoneless', () {
      final csv = utf8.decode(buildContactsCsv(students).sublist(3));
      expect(csv, contains('Phone 1 - Value'));
      expect(csv, contains('01011111111'));
      expect(csv, isNot(contains('ليلى')));

      final vcard = utf8.decode(buildStudentsVCard(students));
      expect(vcard, contains('BEGIN:VCARD'));
      expect(vcard, contains('TEL;TYPE=CELL:01011111111'));
      expect(vcard, contains('END:VCARD'));
      expect('BEGIN:VCARD'.allMatches(vcard).length, 1);
    });
  });

  group('admin teachers screens', () {
    Future<void> loadCairo(WidgetTester tester) async {
      final loader = FontLoader('Cairo');
      for (final weight in [
        'Cairo-Regular',
        'Cairo-SemiBold',
        'Cairo-Bold',
        'Cairo-ExtraBold',
        'Cairo-Black',
      ]) {
        loader.addFont(rootBundle.load('assets/fonts/$weight.ttf'));
      }
      await loader.load();
      final icons = File(
        '${Platform.environment['FLUTTER_ROOT'] ?? '/tmp/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      );
      if (icons.existsSync()) {
        final iconLoader = FontLoader('MaterialIcons')
          ..addFont(Future.value(icons.readAsBytesSync().buffer.asByteData()));
        await iconLoader.load();
      }
    }

    Widget app({
      required MockAdminTeachersRepository repository,
      required _FakeSharer sharer,
      ThemeMode themeMode = ThemeMode.light,
    }) {
      final router = GoRouter(
        initialLocation: '/admin/teachers',
        routes: [
          GoRoute(
            path: '/admin/teachers',
            builder: (context, state) => const AdminTeachersPage(),
          ),
          GoRoute(
            path: '/admin/teachers/:teacherId',
            builder: (context, state) => AdminTeacherStudentsPage(
              teacherId: state.pathParameters['teacherId']!,
              teacher: state.extra is AdminTeacherSummary
                  ? state.extra as AdminTeacherSummary
                  : null,
            ),
          ),
          GoRoute(
            path: '/admin',
            builder: (context, state) => const Scaffold(body: Text('admin')),
          ),
          GoRoute(
            path: '/admin/support',
            builder: (context, state) => const Scaffold(body: Text('support')),
          ),
        ],
      );
      return ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(MockAuthRepository()),
          adminTeachersRepositoryProvider.overrideWithValue(repository),
          exportSharerProvider.overrideWithValue(sharer),
          packagesProvider.overrideWith(
            (ref) async => const [
              SubscriptionPackage(
                id: 'package-30',
                name: 'باقة شهر',
                codeCount: 100,
                durationDays: 30,
                price: 500,
              ),
              SubscriptionPackage(
                id: 'package-90',
                name: 'باقة ترم',
                codeCount: 300,
                durationDays: 90,
                price: 1200,
              ),
            ],
          ),
        ],
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: BorhanTheme.light,
          darkTheme: BorhanTheme.dark,
          themeMode: themeMode,
          routerConfig: router,
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      );
    }

    testWidgets(
      'teacher list -> students with end dates, no quizzes or grades, '
      'renew all and export work',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2160);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final repository = MockAdminTeachersRepository();
        final sharer = _FakeSharer();
        await tester.pumpWidget(app(repository: repository, sharer: sharer));
        await tester.pumpAndSettle();

        expect(find.text('المدرسين'), findsWidgets);
        expect(find.text('د. محمد أحمد'), findsOneWidget);
        expect(find.textContaining('3 طالب'), findsOneWidget);

        await tester.tap(find.text('د. محمد أحمد'));
        await tester.pumpAndSettle();

        expect(find.text('أحمد سامي'), findsOneWidget);
        expect(find.textContaining('ينتهي 2027-01-15'), findsOneWidget);
        expect(find.textContaining('منتهي'), findsOneWidget);
        // The admin view never shows quizzes or grades.
        expect(find.textContaining('كويز'), findsNothing);
        expect(find.textContaining('درجة'), findsNothing);
        expect(find.textContaining('امتحان'), findsNothing);

        // Export this teacher's students as Excel through the sharer.
        await tester.tap(find.text('تصدير طلاب المدرس'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Excel'));
        await tester.pumpAndSettle();
        expect(sharer.shared.length, 1);
        expect(sharer.shared.single.fileName, endsWith('.xlsx'));
        expect(sharer.shared.single.bytes.sublist(0, 4), [
          0x50,
          0x4B,
          0x03,
          0x04,
        ]);

        // Renew everyone: confirmation names the counts, then dates move.
        await tester.tap(find.text('تجديد شهر لكل الطلاب'));
        await tester.pumpAndSettle();
        expect(find.text('تجديد شهر لكل الطلاب؟'), findsOneWidget);
        await tester.tap(find.text('تجديد الكل'));
        await tester.pumpAndSettle();
        expect(find.textContaining('اتجدد 2 طالب'), findsOneWidget);
        final students = await repository.getStudents('teacher-001');
        expect(
          students.singleWhere((s) => s.id == 'student-001').subscriptionEndsAt,
          DateTime(2027, 2, 15),
        );
      },
    );

    testWidgets('adding a code shows it inside the teacher package', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2160);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repository = MockAdminTeachersRepository();
      await tester.pumpWidget(
        app(repository: repository, sharer: _FakeSharer()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('أ. منى إبراهيم'));
      await tester.pumpAndSettle();

      // First code: the admin picks the package once.
      await tester.tap(find.text('إضافة كود جديد لباقة المدرس'));
      await tester.pumpAndSettle();
      expect(find.text('باقة المدرس'), findsOneWidget);
      await tester.tap(find.textContaining('باقة ترم'));
      await tester.pumpAndSettle();
      expect(find.text('كود جديد جاهز'), findsOneWidget);
      expect(
        find.textContaining('دخل باقة «باقة ترم» تلقائيًا'),
        findsOneWidget,
      );
      await tester.tap(find.text('تمام'));
      await tester.pumpAndSettle();

      // Second code: no package choice, it joins automatically.
      await tester.tap(find.text('إضافة كود جديد لباقة المدرس'));
      await tester.pumpAndSettle();
      expect(find.text('كود جديد جاهز'), findsOneWidget);
      expect(repository.createdCodes.length, 2);
      expect(
        repository.createdCodes.every((c) => c.packageId == 'package-90'),
        isTrue,
      );
    });

    for (final (suffix, mode) in [
      ('light', ThemeMode.light),
      ('dark', ThemeMode.dark),
    ]) {
      testWidgets('goldens: teachers and students, $suffix', (tester) async {
        await loadCairo(tester);
        tester.view.physicalSize = const Size(1080, 2160);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          app(
            repository: MockAdminTeachersRepository(),
            sharer: _FakeSharer(),
            themeMode: mode,
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/14_admin_teachers_$suffix.png'),
        );

        await tester.tap(find.text('د. محمد أحمد'));
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/15_admin_teacher_students_$suffix.png'),
        );
      });
    }
  });
}

class _SharedFile {
  const _SharedFile(this.fileName, this.bytes, this.mimeType);
  final String fileName;
  final Uint8List bytes;
  final String mimeType;
}

class _FakeSharer implements ExportSharer {
  final List<_SharedFile> shared = [];

  @override
  Future<void> share({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    shared.add(_SharedFile(fileName, bytes, mimeType));
  }
}
