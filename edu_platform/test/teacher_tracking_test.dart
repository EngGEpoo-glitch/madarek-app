// Teacher tracking: per lecture, who handed in the كويز/واجب/امتحان, who
// has not yet, who closed the full mark, and who recorded attendance.
// Archived students never appear; a late joiner is not counted missing or
// absent for what already existed before they joined.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:madarek/core/error/failures.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/features/attendance/data/repositories/mock_attendance_repository.dart';
import 'package:madarek/features/attendance/domain/attendance.dart';
import 'package:madarek/features/attendance/presentation/attendance_providers.dart';
import 'package:madarek/features/lecture/domain/lecture_page.dart';
import 'package:madarek/features/lecture/domain/repositories/lecture_repository.dart';
import 'package:madarek/features/teacher_tracking/data/repositories/mock_teacher_tracking_repository.dart';
import 'package:madarek/features/teacher_tracking/domain/lecture_tracking.dart';
import 'package:madarek/features/teacher_tracking/presentation/teacher_tracking_providers.dart';
import 'package:madarek/features/teacher_tracking/presentation/teacher_tracking_section.dart';
import 'package:madarek/shared/models/grading_submission.dart';
import 'package:madarek/shared/models/lecture.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';
import 'package:madarek/shared/models/parent_report.dart';

final _joinedEarly = DateTime(2026, 1, 1);
final _joinedLate = DateTime(2026, 6, 1);

ParentReportStudent _student(
  String id,
  String name, {
  int grade = 3,
  String status = 'active',
  DateTime? joinedAt,
}) => ParentReportStudent(
  id: id,
  name: name,
  grade: grade,
  parentPhone: '01000000000',
  status: status,
  joinedAt: joinedAt ?? _joinedEarly,
);

final _students = [
  _student('s1', 'أحمد محمد'),
  _student('s2', 'منى علي'),
  _student('s3', 'خالد سمير', joinedAt: _joinedLate),
  _student('s4', 'طالب مؤرشف', status: 'archived'),
  _student('s5', 'طالب صف تاني', grade: 2),
];

final _lectures = [
  Lecture(
    id: 'lecture-1',
    title: 'الخلية ووظائفها',
    teacherId: 'teacher-001',
    grade: 3,
    sequence: 1,
    createdAt: DateTime(2026, 2, 1),
  ),
  Lecture(
    id: 'lecture-2',
    title: 'الدورة الدموية',
    teacherId: 'teacher-001',
    grade: 3,
    sequence: 2,
    createdAt: DateTime(2026, 2, 8),
  ),
];

LectureAssessment _assessment(
  String quizId,
  QuizType type, {
  String lectureId = 'lecture-1',
}) => LectureAssessment(
  quizId: quizId,
  lectureId: lectureId,
  title: '${type.label} الخلية',
  type: type,
  totalScore: 6,
  createdAt: DateTime(2026, 2, 2),
);

GradingSubmission _submission(
  String studentId,
  String quizId,
  QuizType type, {
  int? score,
}) => GradingSubmission(
  id: 'sub-$studentId-$quizId',
  quizId: quizId,
  lectureId: 'lecture-1',
  studentId: studentId,
  studentName: '',
  quizTitle: '${type.label} الخلية',
  type: type,
  totalScore: 6,
  questions: const [],
  answers: const {},
  score: score,
  submittedAt: DateTime(2026, 2, 3),
);

final _trackingData = LectureTrackingData(
  assessments: [
    _assessment('quiz-1', QuizType.quiz),
    _assessment('homework-1', QuizType.homework),
    // No exam on this lecture: the «مفيش امتحان» state.
  ],
  submissions: [
    _submission('s1', 'quiz-1', QuizType.quiz, score: 6),
    _submission('s1', 'quiz-1', QuizType.quiz, score: 4),
    _submission('s2', 'quiz-1', QuizType.quiz, score: 5),
    _submission('s1', 'homework-1', QuizType.homework, score: 2),
    _submission('s2', 'homework-1', QuizType.homework),
  ],
);

class _FakeLectureRepository implements LectureRepository {
  @override
  Future<AppResult<List<Lecture>>> getLectures() async => AppSuccess(_lectures);

  @override
  Future<AppResult<LecturePage>> getLecturePage({
    Lecture? after,
    int limit = 20,
  }) async => AppSuccess(LecturePage.from(_lectures, limit));
}

Widget _scoped({
  bool dark = false,
  required List<ParentReportStudent> opened,
}) => ProviderScope(
  overrides: [
    lectureRepositoryProvider.overrideWithValue(_FakeLectureRepository()),
    teacherTrackingRepositoryProvider.overrideWithValue(
      MockTeacherTrackingRepository(data: {'lecture-1': _trackingData}),
    ),
    attendanceRepositoryProvider.overrideWithValue(
      MockAttendanceRepository(
        records: const [
          AttendanceRecord(
            studentId: 's1',
            lectureId: 'lecture-1',
            teacherId: 'teacher-001',
            studentName: 'أحمد محمد',
            grade: 3,
            centerName: 'سنتر النور',
          ),
        ],
      ),
    ),
  ],
  child: MaterialApp(
    theme: dark ? BorhanTheme.dark : BorhanTheme.light,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: Scaffold(
      body: SingleChildScrollView(
        child: TeacherTrackingSection(
          students: _students,
          onOpenStudent: opened.add,
        ),
      ),
    ),
  ),
);

void main() {
  group('tracking domain', () {
    test('submitted, missing, full marks and late joiner are separated', () {
      final result = trackAssessment(
        students: _students.where((s) => s.grade == 3).toList(),
        assessment: _assessment('quiz-1', QuizType.quiz),
        submissions: _trackingData.submissions,
      );
      // Archived s4 never appears.
      expect(result.rows.map((r) => r.student.id), ['s1', 's2', 's3']);
      expect(result.submittedCount, 2);
      expect(result.missingCount, 0);
      expect(result.fullMarksCount, 1);
      expect(result.joinedLateCount, 1);
      // Best attempt wins: s1 closed it on the 6, not the later 4.
      expect(result.rows.first.state, TrackingState.fullMarks);
      expect(result.rows.first.submission!.score, 6);
    });

    test('ungraded hand-in is submitted, not full and not missing', () {
      final result = trackAssessment(
        students: _students.where((s) => s.grade == 3).toList(),
        assessment: _assessment('homework-1', QuizType.homework),
        submissions: _trackingData.submissions,
      );
      expect(result.submittedCount, 2);
      expect(result.fullMarksCount, 0);
      expect(result.rows[1].state, TrackingState.ungraded);
    });

    test('no assessment of the type is its own empty state', () {
      final result = trackAssessment(
        students: _students,
        assessment: null,
        submissions: const [],
      );
      expect(result.hasAssessment, isFalse);
      expect(result.rows, isEmpty);
    });

    test('attendance: present, absent, late joiner not absent', () {
      final result = trackAttendance(
        students: _students.where((s) => s.grade == 3).toList(),
        records: const [
          AttendanceRecord(
            studentId: 's1',
            lectureId: 'lecture-1',
            teacherId: 'teacher-001',
            studentName: 'أحمد محمد',
            grade: 3,
            centerName: 'سنتر النور',
          ),
        ],
        lectureCreatedAt: DateTime(2026, 2, 1),
      );
      expect(result.presentCount, 1);
      expect(result.absentCount, 1);
      expect(result.joinedLateCount, 1);
    });

    test('without join dates a missing student counts missing', () {
      final result = trackAssessment(
        students: [
          const ParentReportStudent(
            id: 's9',
            name: 'طالب قديم',
            grade: 3,
            parentPhone: '',
          ),
        ],
        assessment: _assessment('quiz-1', QuizType.quiz),
        submissions: const [],
      );
      expect(result.missingCount, 1);
    });
  });

  group('tracking section', () {
    for (final dark in [false, true]) {
      testWidgets('quiz tab stats and rows in ${dark ? 'dark' : 'light'}', (
        tester,
      ) async {
        final opened = <ParentReportStudent>[];
        await tester.pumpWidget(_scoped(dark: dark, opened: opened));
        await tester.pumpAndSettle();

        expect(find.text('تقارير المحاضرات'), findsOneWidget);
        expect(find.text('سلّم 2'), findsOneWidget);
        expect(find.text('لسه 0'), findsOneWidget);
        expect(find.text('قفّل الدرجة 1'), findsOneWidget);
        expect(find.text('انضم متأخر 1'), findsOneWidget);
        expect(find.text('قفّل الدرجة • 6 من 6'), findsOneWidget);
        expect(find.text('5 من 6'), findsOneWidget);
        expect(find.text('انضم بعد نزولها'), findsOneWidget);
        // Archived and other-grade students never appear; no phone shows.
        expect(find.text('طالب مؤرشف'), findsNothing);
        expect(find.text('طالب صف تاني'), findsNothing);
        expect(find.textContaining('01000000000'), findsNothing);

        // Tapping a student opens their page.
        await tester.tap(find.byKey(const Key('tracking-student-s2')));
        expect(opened.single.id, 's2');
      });
    }

    testWidgets('exam tab says there is no exam on this lecture', (
      tester,
    ) async {
      await tester.pumpWidget(_scoped(opened: []));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tracking-tab-exam')));
      await tester.pumpAndSettle();
      expect(find.text('مفيش امتحان في المحاضرة دي.'), findsOneWidget);
    });

    testWidgets('homework tab, full-marks filter and search', (tester) async {
      await tester.pumpWidget(_scoped(opened: []));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tracking-tab-homework')));
      await tester.pumpAndSettle();
      expect(find.text('2 من 6'), findsOneWidget);
      expect(find.text('سلّم • قيد التصحيح'), findsOneWidget);

      await tester.tap(find.byKey(const Key('tracking-tab-quiz')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tracking-filter-fullMarks')));
      await tester.pumpAndSettle();
      expect(find.text('أحمد محمد'), findsOneWidget);
      expect(find.text('منى علي'), findsNothing);

      await tester.tap(find.byKey(const Key('tracking-filter-all')));
      await tester.enterText(find.byKey(const Key('tracking-search')), 'منى');
      await tester.pumpAndSettle();
      expect(find.text('منى علي'), findsOneWidget);
      expect(find.text('أحمد محمد'), findsNothing);
    });

    testWidgets('attendance tab counts present and absent', (tester) async {
      await tester.pumpWidget(_scoped(opened: []));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tracking-tab-attendance')));
      await tester.pumpAndSettle();
      expect(find.text('حضر 1'), findsOneWidget);
      expect(find.text('لسه 1'), findsOneWidget);
      expect(find.text('حضر'), findsOneWidget);
      expect(find.textContaining('سنتر النور'), findsOneWidget);
      expect(find.text('انضم بعدها'), findsOneWidget);
    });

    for (final dark in [false, true]) {
      testWidgets('golden tracking ${dark ? 'dark' : 'light'}', (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_scoped(dark: dark, opened: []));
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(TeacherTrackingSection),
          matchesGoldenFile(
            'goldens/teacher_tracking_${dark ? 'dark' : 'light'}.png',
          ),
        );
      });
    }
  });
}
