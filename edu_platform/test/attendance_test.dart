// Attendance: after finishing a lecture 100% the student writes name,
// grade and center name and is recorded present; before 100% there is no
// form. The teacher's «الطلاب» tab shows the count and حضر/لسه per student.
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
import 'package:madarek/features/attendance/presentation/teacher_attendance_section.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_repository.dart';
import 'package:madarek/shared/models/parent_report.dart';

Widget _scoped(
  Widget home, {
  bool dark = false,
  MockAttendanceRepository? repo,
}) => ProviderScope(
  overrides: [
    attendanceRepositoryProvider.overrideWithValue(
      repo ?? MockAttendanceRepository(),
    ),
    lectureRepositoryProvider.overrideWithValue(MockLectureRepository()),
  ],
  child: MaterialApp(
    theme: dark ? BorhanTheme.dark : BorhanTheme.light,
    home: Scaffold(body: home),
  ),
);

void main() {
  group('attendance rules in the app', () {
    test('the finish line is 100% watched', () {
      expect(canRecordAttendance(0), isFalse);
      expect(canRecordAttendance(0.8), isFalse);
      expect(canRecordAttendance(0.98), isFalse);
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

    test('recording below 100% is refused, at 100% it records', () async {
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

      repo.watchedPercent = 1;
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
      testWidgets('no form before 100% in ${dark ? 'dark' : 'light'}', (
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
        expect(
          find.textContaining('بيفتح بعد ما تخلص المحاضرة 100٪'),
          findsOneWidget,
        );
      });

      testWidgets(
        'form records name, grade and center in ${dark ? 'dark' : 'light'}',
        (tester) async {
          final repo = MockAttendanceRepository(watchedPercent: 1);
          await tester.pumpWidget(
            _scoped(
              const AttendanceFormButton(
                lectureId: 'lecture-001',
                watchedPercent: 1,
              ),
              dark: dark,
              repo: repo,
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('record-attendance')));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(const Key('attendance-name')),
            'أحمد محمد',
          );
          await tester.tap(find.byKey(const Key('attendance-grade')));
          await tester.pumpAndSettle();
          await tester.tap(find.text('الصف 3').last);
          await tester.pumpAndSettle();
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
            const SingleChildScrollView(
              child: TeacherAttendanceSection(
                students: [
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
        expect(find.text('2 طالب'), findsOneWidget);
        expect(find.text('حضر 1 من 2'), findsOneWidget);
        expect(find.text('حضر'), findsOneWidget);
        expect(find.text('لسه'), findsOneWidget);
        expect(find.textContaining('سنتر النور'), findsOneWidget);
      });
    }
  });
}
