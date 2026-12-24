// Attendance: after really watching 90% of a lecture the student confirms
// the form — name and grade filled from their app data and locked, only
// the center typed — and is recorded present; before 90% there is no
// form. The teacher's «الطلاب» tab shows the count and حضر/لسه per student.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:madarek/core/error/failures.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/features/attendance/data/repositories/mock_attendance_repository.dart';
import 'package:madarek/features/attendance/domain/attendance.dart';
import 'package:madarek/features/attendance/presentation/attendance_form_dialog.dart';
import 'package:madarek/features/attendance/presentation/attendance_providers.dart';
import 'package:madarek/features/teacher_tracking/data/repositories/mock_teacher_tracking_repository.dart';
import 'package:madarek/features/teacher_tracking/presentation/teacher_tracking_providers.dart';
import 'package:madarek/features/teacher_tracking/presentation/teacher_tracking_section.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_repository.dart';
import 'package:madarek/features/student/domain/models/student_profile.dart';
import 'package:madarek/features/student/domain/repositories/student_repository.dart';
import 'package:madarek/features/student/presentation/providers/student_providers.dart';
import 'package:madarek/shared/models/parent_report.dart';

Future<void> _loadFonts() async {
  final cairo = FontLoader('Cairo');
  for (final weight in [
    'Cairo-Regular',
    'Cairo-SemiBold',
    'Cairo-Bold',
    'Cairo-ExtraBold',
    'Cairo-Black',
  ]) {
    cairo.addFont(rootBundle.load('assets/fonts/$weight.ttf'));
  }
  await cairo.load();
  final icons = File(
    '${Platform.environment['FLUTTER_ROOT'] ?? '/tmp/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(icons.readAsBytesSync().buffer.asByteData()));
    await loader.load();
  }
}

class _FakeStudentRepository implements StudentRepository {
  @override
  Future<StudentProfile> getCurrentStudent() async => const StudentProfile(
    id: 'student-001',
    name: 'أحمد محمد',
    teacherId: 'teacher-001',
    grade: 3,
    parentPhone: '01000000001',
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _scoped(
  Widget home, {
  bool dark = false,
  MockAttendanceRepository? repo,
}) => ProviderScope(
  overrides: [
    attendanceRepositoryProvider.overrideWithValue(
      repo ?? MockAttendanceRepository(),
    ),
    teacherTrackingRepositoryProvider.overrideWithValue(
      const MockTeacherTrackingRepository(),
    ),
    lectureRepositoryProvider.overrideWithValue(MockLectureRepository()),
    studentRepositoryProvider.overrideWithValue(_FakeStudentRepository()),
  ],
  child: MaterialApp(
    theme: dark ? BorhanTheme.dark : BorhanTheme.light,
    home: Scaffold(body: home),
  ),
);

void main() {
  group('attendance rules in the app', () {
    test('the finish line is 90% really watched', () {
      expect(attendanceWatchGate, 0.90);
      expect(canRecordAttendance(0), isFalse);
      expect(canRecordAttendance(0.8), isFalse);
      expect(canRecordAttendance(0.89), isFalse);
      expect(canRecordAttendance(0.9), isTrue);
      expect(canRecordAttendance(1), isTrue);
    });

    test('form needs name, grade and center name', () {
      expect(
        attendanceFormError(name: '', grade: 3, centerName: 'النور'),
        isNotNull,
      );
      expect(
        attendanceFormError(
          name: 'أحمد محمد',
          grade: null,
          centerName: 'النور',
        ),
        isNotNull,
      );
      expect(
        attendanceFormError(name: 'أحمد محمد', grade: 3, centerName: ''),
        isNotNull,
      );
      expect(
        attendanceFormError(name: 'أحمد محمد', grade: 3, centerName: 'النور'),
        isNull,
      );
    });

    test('recording below 90% is refused, at 90% it records', () async {
      final repo = MockAttendanceRepository(watchedPercent: 0.8);
      await expectLater(
        repo.recordAttendance(
          lectureId: 'lecture-001',
          studentName: 'أحمد محمد',
          grade: 3,
          centerName: 'سنتر النور',
        ),
        throwsA(isA<AppFailure>()),
      );
      expect(repo.records, isEmpty);

      repo.watchedPercent = 0.9;
      final record = await repo.recordAttendance(
        lectureId: 'lecture-001',
        studentName: 'أحمد محمد',
        grade: 3,
        centerName: 'سنتر النور',
      );
      expect(record.studentName, 'أحمد محمد');
      expect(record.grade, 3);
      expect(record.centerName, 'سنتر النور');
      expect(await repo.myAttendance('lecture-001'), isNotNull);
    });

    test('حضر / لسه per student', () {
      const records = [
        AttendanceRecord(
          studentId: 's1',
          lectureId: 'lecture-001',
          teacherId: 'teacher-001',
          studentName: 'أحمد',
          grade: 3,
          centerName: 'النور',
        ),
      ];
      expect(attendanceStateFor('s1', records), AttendanceState.present);
      expect(attendanceStateFor('s2', records), AttendanceState.notYet);
    });
  });

  group('attendance form', () {
    for (final dark in [false, true]) {
      testWidgets('no form before 90% in ${dark ? 'dark' : 'light'}', (
        tester,
      ) async {
        await tester.pumpWidget(
          _scoped(
            const AttendanceFormButton(
              lectureId: 'lecture-001',
              watchedPercent: 0.8,
            ),
            dark: dark,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('record-attendance')), findsNothing);
        expect(find.textContaining('بيفتح بعد مشاهدة 90٪'), findsOneWidget);
      });

      testWidgets(
        'name and grade auto-filled and locked, only center typed, in ${dark ? 'dark' : 'light'}',
        (tester) async {
          final repo = MockAttendanceRepository(watchedPercent: 0.9);
          await tester.pumpWidget(
            _scoped(
              const AttendanceFormButton(
                lectureId: 'lecture-001',
                watchedPercent: 0.9,
              ),
              dark: dark,
              repo: repo,
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('record-attendance')));
          await tester.pumpAndSettle();
          // الاسم والصف من بيانات الطالب ومقفولين؛ السنتر بس يدوي.
          final nameField = tester.widget<TextField>(
            find.byKey(const Key('attendance-name')),
          );
          expect(nameField.controller!.text, 'أحمد محمد');
          expect(nameField.readOnly, isTrue);
          final gradeField = tester.widget<TextField>(
            find.byKey(const Key('attendance-grade')),
          );
          expect(gradeField.controller!.text, 'الصف 3');
          expect(gradeField.readOnly, isTrue);
          await tester.enterText(
            find.byKey(const Key('attendance-center')),
            'سنتر النور',
          );
          await tester.tap(find.byKey(const Key('submit-attendance')));
          await tester.pumpAndSettle();

          expect(repo.records, hasLength(1));
          expect(repo.records.single.studentName, 'أحمد محمد');
          expect(repo.records.single.grade, 3);
          expect(repo.records.single.centerName, 'سنتر النور');
          expect(find.textContaining('حضورك متسجل'), findsOneWidget);
        },
      );
    }
  });

  for (final dark in [false, true]) {
    testWidgets('golden attendance form ${dark ? 'dark' : 'light'}', (
      tester,
    ) async {
      await _loadFonts();
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _scoped(
          const AttendanceFormButton(
            lectureId: 'lecture-001',
            watchedPercent: 0.92,
          ),
          dark: dark,
          repo: MockAttendanceRepository(watchedPercent: 0.92),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('record-attendance')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/attendance_form_${dark ? 'dark' : 'light'}.png',
        ),
      );
    });
  }

  group('teacher attendance section', () {
    for (final dark in [false, true]) {
      testWidgets('count and حضر/لسه in ${dark ? 'dark' : 'light'}', (
        tester,
      ) async {
        final repo = MockAttendanceRepository(
          records: const [
            AttendanceRecord(
              studentId: 'student-001',
              lectureId: 'lecture-001',
              teacherId: 'teacher-001',
              studentName: 'أحمد محمد',
              grade: 3,
              centerName: 'سنتر النور',
            ),
          ],
        );
        await tester.pumpWidget(
          _scoped(
            SingleChildScrollView(
              child: TeacherTrackingSection(
                onOpenStudent: (_) {},
                students: const [
                  ParentReportStudent(
                    id: 'student-001',
                    name: 'أحمد محمد',
                    grade: 3,
                    parentPhone: '01000000001',
                  ),
                  ParentReportStudent(
                    id: 'student-002',
                    name: 'منى علي',
                    grade: 3,
                    parentPhone: '01000000002',
                  ),
                ],
              ),
            ),
            dark: dark,
            repo: repo,
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('tracking-tab-attendance')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('tracking-tab-attendance')));
        await tester.pumpAndSettle();
        expect(find.text('حضر 1'), findsOneWidget);
        expect(find.text('لسه 1'), findsOneWidget);
        expect(find.text('حضر'), findsOneWidget);
        expect(find.text('لسه'), findsOneWidget);
        expect(find.textContaining('سنتر النور'), findsOneWidget);
      });
    }
  });
}
