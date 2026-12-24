import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/providers/auth_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/attendance/domain/attendance.dart';
import 'package:madarek/features/reports/presentation/providers/parent_reports_providers.dart';
import 'package:madarek/features/teacher_tracking/domain/lecture_tracking.dart';
import 'package:madarek/features/teacher_student_profile/data/repositories/mock_student_profile_repository.dart';
import 'package:madarek/features/teacher_student_profile/domain/student_profile.dart';
import 'package:madarek/features/teacher_student_profile/presentation/pages/teacher_student_profile_page.dart';
import 'package:madarek/features/teacher_student_profile/presentation/providers/student_profile_providers.dart';
import 'package:madarek/shared/models/app_user.dart';
import 'package:madarek/shared/models/grading_submission.dart';
import 'package:madarek/shared/models/lecture.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';
import 'package:madarek/shared/models/parent_report.dart';
import 'package:madarek/shared/models/xp_award.dart';

Lecture _lecture(String id, {int grade = 3, int sequence = 1}) => Lecture(
  id: id,
  title: 'محاضرة $id',
  teacherId: 'teacher-001',
  grade: grade,
  sequence: sequence,
);

GradingSubmission _result({
  String title = 'امتحان الوحدة الأولى',
  QuizType type = QuizType.exam,
  int totalScore = 10,
  int? score,
  DateTime? submittedAt,
}) => GradingSubmission(
  id: 'submission-$title',
  quizId: 'quiz-$title',
  lectureId: 'lecture-1',
  studentId: 'student-001',
  studentName: 'سارة أحمد',
  quizTitle: title,
  type: type,
  totalScore: totalScore,
  questions: const [],
  answers: const {},
  score: score,
  submittedAt: submittedAt,
);

StudentProfile _profile({
  String parentPhone = '01001234567',
  List<Lecture>? lectures,
  List<LectureWatchRecord>? watchRecords,
  List<GradingSubmission>? submissions,
  XpSummary xp = const XpSummary(total: 40, lectureAwards: 1, quizAwards: 1),
  List<LectureAssessment>? assessments,
  List<AttendanceRecord>? attendanceRecords,
}) => StudentProfile(
  student: ParentReportStudent(
    id: 'student-001',
    name: 'سارة أحمد',
    grade: 3,
    parentPhone: parentPhone,
  ),
  lectures:
      lectures ??
      [
        _lecture('lecture-1'),
        _lecture('lecture-2', sequence: 2),
        _lecture('lecture-3', sequence: 3),
      ],
  watchRecords:
      watchRecords ??
      [
        LectureWatchRecord(
          lectureId: 'lecture-1',
          watchedPercent: 0.95,
          completed: true,
          updatedAt: DateTime(2026, 12, 18, 10),
        ),
        LectureWatchRecord(
          lectureId: 'lecture-2',
          watchedPercent: 0.4,
          updatedAt: DateTime(2026, 12, 19, 12),
        ),
      ],
  submissions:
      submissions ??
      [
        _result(score: 8, submittedAt: DateTime(2026, 12, 19, 13)),
        _result(
          title: 'كويز الدرس الأول',
          type: QuizType.quiz,
          totalScore: 5,
          score: 5,
          submittedAt: DateTime(2026, 12, 18, 11),
        ),
        _result(
          title: 'واجب الدرس الثاني',
          type: QuizType.homework,
          totalScore: 5,
          submittedAt: DateTime(2026, 12, 19, 14),
        ),
      ],
  xp: xp,
  assessments:
      assessments ??
      const [
        LectureAssessment(
          quizId: 'quiz-امتحان الوحدة الأولى',
          lectureId: 'lecture-1',
          title: 'امتحان الوحدة الأولى',
          type: QuizType.exam,
          totalScore: 10,
        ),
        LectureAssessment(
          quizId: 'quiz-كويز الدرس الأول',
          lectureId: 'lecture-1',
          title: 'كويز الدرس الأول',
          type: QuizType.quiz,
          totalScore: 5,
        ),
        LectureAssessment(
          quizId: 'quiz-واجب الدرس الثاني',
          lectureId: 'lecture-1',
          title: 'واجب الدرس الثاني',
          type: QuizType.homework,
          totalScore: 5,
        ),
        // Exists on lecture-2, never handed in: the missing row.
        LectureAssessment(
          quizId: 'quiz-exam-2',
          lectureId: 'lecture-2',
          title: 'امتحان الدرس الثاني',
          type: QuizType.exam,
          totalScore: 10,
        ),
      ],
  attendanceRecords:
      attendanceRecords ??
      const [
        AttendanceRecord(
          studentId: 'student-001',
          lectureId: 'lecture-1',
          teacherId: 'teacher-001',
          studentName: 'سارة أحمد',
          grade: 3,
          centerName: 'سنتر النور',
        ),
      ],
);

Widget _page({
  required StudentProfile profile,
  required List<Uri> launched,
  ThemeData? theme,
}) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(MockAuthRepository()),
    authControllerProvider.overrideWith(
      (ref) => AuthController(MockAuthRepository())
        ..syncUser(
          const AppUser(
            id: 'teacher-001',
            name: 'د. محمد أحمد',
            role: UserRole.teacher,
          ),
        ),
    ),
    studentProfileRepositoryProvider.overrideWithValue(
      MockStudentProfileRepository(profiles: {profile.student.id: profile}),
    ),
    externalLauncherProvider.overrideWithValue((uri) async {
      launched.add(uri);
      return true;
    }),
  ],
  child: MaterialApp(
    theme: theme ?? AppTheme.light,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: TeacherStudentProfilePage(studentId: profile.student.id),
  ),
);

void main() {
  group('attendance and watch progress', () {
    test('counts attended and completed lectures from stored progress', () {
      final profile = _profile();
      expect(profile.totalLectures, 3);
      expect(profile.attendedCount, 2);
      expect(profile.completedCount, 1);
      expect(profile.entries[0].watchedPercentLabel, 95);
      expect(profile.entries[1].watchedPercentLabel, 40);
      expect(profile.entries[2].watchedPercentLabel, 0);
      expect(profile.entries[2].attended, isFalse);
      expect(profile.averageWatchPercentLabel, 45);
    });

    test('80% watched completes a lecture even without the stored flag', () {
      final profile = _profile(
        watchRecords: const [
          LectureWatchRecord(lectureId: 'lecture-1', watchedPercent: 0.8),
          LectureWatchRecord(lectureId: 'lecture-2', watchedPercent: 0.79),
        ],
      );
      expect(profile.entries[0].completed, isTrue);
      expect(profile.entries[1].completed, isFalse);
      expect(profile.completedCount, 1);
    });

    test('out-of-range and non-numeric watch values are clamped', () {
      final profile = _profile(
        watchRecords: const [
          LectureWatchRecord(lectureId: 'lecture-1', watchedPercent: 1.7),
          LectureWatchRecord(lectureId: 'lecture-2', watchedPercent: -0.5),
          LectureWatchRecord(
            lectureId: 'lecture-3',
            watchedPercent: double.nan,
          ),
        ],
      );
      expect(profile.entries[0].watchedPercentLabel, 100);
      expect(profile.entries[1].watchedPercentLabel, 0);
      expect(profile.entries[1].attended, isFalse);
      expect(profile.entries[2].watchedPercentLabel, 0);
    });

    test('lectures of another grade never enter the profile', () {
      final profile = _profile(
        lectures: [_lecture('lecture-1'), _lecture('lecture-9', grade: 4)],
      );
      expect(profile.totalLectures, 1);
      expect(profile.entries.single.lecture.id, 'lecture-1');
    });

    test('no lectures means honest zeroes, not a crash', () {
      final profile = _profile(
        lectures: const [],
        watchRecords: const [],
        submissions: const [],
        xp: XpSummary.empty,
      );
      expect(profile.totalLectures, 0);
      expect(profile.attendedCount, 0);
      expect(profile.averageWatchFraction, 0);
      expect(profile.countedAverageFraction, isNull);
      expect(profile.lastActivityAt, isNull);
    });

    test('duplicate watch records keep the furthest watch', () {
      final profile = _profile(
        watchRecords: const [
          LectureWatchRecord(lectureId: 'lecture-1', watchedPercent: 0.9),
          LectureWatchRecord(lectureId: 'lecture-1', watchedPercent: 0.2),
        ],
      );
      expect(profile.entries[0].watchedPercentLabel, 90);
    });
  });

  group('grades and activity', () {
    test('quizzes, exams and homework are separated', () {
      final profile = _profile();
      expect(profile.quizResults.single.quizTitle, 'كويز الدرس الأول');
      expect(profile.examResults.single.quizTitle, 'امتحان الوحدة الأولى');
      expect(profile.homeworkResults.single.quizTitle, 'واجب الدرس الثاني');
      expect(profile.countedResults.length, 2);
      expect(profile.pendingGradingCount, 1);
      expect(profile.countedAverageFraction, 0.8);
    });

    test('a score above the total cannot push the average past 100%', () {
      final profile = _profile(submissions: [_result(score: 15)]);
      expect(profile.countedAverageFraction, 1);
    });

    test('last activity is the newest watch, hand-in or grading', () {
      final profile = _profile();
      expect(profile.lastActivityAt, DateTime(2026, 12, 19, 14));
    });
  });

  group('the parent report message', () {
    test('carries attendance, watch, counted grades and activity', () {
      final report = StudentProfileParentReport(
        profile: _profile(),
        teacherName: 'د. محمد أحمد',
      );
      final text = report.text;
      expect(text, contains('تقرير متابعة الطالب: سارة أحمد'));
      expect(text, contains('حضر 2 من 3 محاضرة، وأكمل 1 منها.'));
      expect(text, contains('متوسط نسبة مشاهدة المحاضرات: 45٪'));
      expect(text, contains('امتحان الوحدة الأولى (امتحان): 8 من 10'));
      expect(text, contains('واجب الدرس الثاني (واجب): قيد التصحيح'));
      expect(text, contains('المجموع في الاختبارات المصححة: 8 من 10'));
      expect(text, contains('نقاط الخبرة: 40 نقطة خبرة (المستوى 1)'));
      expect(text, contains('آخر نشاط مسجّل: 19/12/2026'));
      expect(text, endsWith('شكرًا لتعاونكم.\nد. محمد أحمد'));
      // Practice is training the student can retake; it never reaches a
      // parent as a result, exactly as in the existing parent report.
      expect(text, isNot(contains('كويز الدرس الأول')));
    });

    test('says so plainly when there is nothing yet', () {
      final report = StudentProfileParentReport(
        profile: _profile(
          lectures: const [],
          watchRecords: const [],
          submissions: const [],
          xp: XpSummary.empty,
        ),
      );
      expect(report.text, contains('حضر 0 من 0 محاضرة'));
      expect(
        report.text,
        contains('لا توجد نتائج امتحانات أو واجبات مسجّلة حتى الآن.'),
      );
      expect(report.text, isNot(contains('آخر نشاط')));
    });

    test('the WhatsApp link opens the parent chat with the message ready', () {
      final report = StudentProfileParentReport(profile: _profile());
      final uri = report.whatsappUri('201001234567');
      expect(uri.scheme, 'https');
      expect(uri.host, 'wa.me');
      expect(uri.path, '/201001234567');
      expect(uri.queryParameters['text'], report.text);
    });

    test('no lateness signal exists in the profile or the message', () {
      // The owner ruled this out completely: the profile reports what the
      // student did, never a judgement against a schedule.
      final report = StudentProfileParentReport(
        profile: _profile(),
        teacherName: 'د. محمد أحمد',
      );
      for (final word in ['تأخر', 'متأخر', 'تأخير', 'late', 'lateness']) {
        expect(report.text.toLowerCase(), isNot(contains(word)));
      }
    });
  });

  group('the profile screen', () {
    testWidgets('shows watch percentages, grades and activity', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final launched = <Uri>[];
      await tester.pumpWidget(_page(profile: _profile(), launched: launched));
      await tester.pumpAndSettle();

      expect(find.text('سارة أحمد'), findsWidgets);
      // حضر: one recorded attendance out of three lectures.
      expect(find.text('1 من 3'), findsOneWidget);
      expect(find.text('قفّل الدرجة'), findsWidgets);
      expect(find.text('تسليمات ناقصة'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('lecture-watch-lecture-1')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('lecture-watch-lecture-1')))
            .data,
        '95٪',
      );
      // One card per lecture: assessment rows with score/total, the gold
      // full-marks badge, attendance, and the missing row on lecture-2.
      await tester.scrollUntilVisible(
        find.text('كويز الدرس الأول'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('5 من 5'), findsOneWidget);
      expect(find.text('8 من 10'), findsOneWidget);
      expect(find.textContaining('حضر • سنتر النور'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('امتحان الدرس الثاني'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('لسه ما سلّمش'), findsOneWidget);
      expect(find.text('لسه ما حضرش'), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('النشاط'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('نقطة خبرة'), findsWidgets);
    });

    testWidgets('renders in dark mode with the same content', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final launched = <Uri>[];
      await tester.pumpWidget(
        _page(profile: _profile(), launched: launched, theme: AppTheme.dark),
      );
      await tester.pumpAndSettle();
      expect(find.text('سارة أحمد'), findsWidgets);
      expect(find.byKey(const Key('student-profile-whatsapp')), findsOneWidget);
    });

    testWidgets('WhatsApp opens a ready message, it does not send one', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final launched = <Uri>[];
      await tester.pumpWidget(_page(profile: _profile(), launched: launched));
      await tester.pumpAndSettle();

      final button = tester.widget<FilledButton>(
        find.byKey(const Key('student-profile-whatsapp')),
      );
      expect(button.onPressed, isNotNull);
      await tester.ensureVisible(
        find.byKey(const Key('student-profile-whatsapp')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('student-profile-whatsapp')));
      await tester.pumpAndSettle();

      expect(launched.length, 1);
      expect(launched.single.host, 'wa.me');
      expect(launched.single.path, '/201001234567');
      expect(
        launched.single.queryParameters['text'],
        contains('تقرير متابعة الطالب: سارة أحمد'),
      );
      expect(launched.single.queryParameters['text'], contains('د. محمد أحمد'));
    });

    testWidgets('a missing parent number disables the button and says why', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final launched = <Uri>[];
      await tester.pumpWidget(
        _page(
          profile: _profile(parentPhone: ''),
          launched: launched,
        ),
      );
      await tester.pumpAndSettle();

      final button = tester.widget<FilledButton>(
        find.byKey(const Key('student-profile-whatsapp')),
      );
      expect(button.onPressed, isNull);
      await tester.scrollUntilVisible(
        find.text('لا يمكن إرسال التقرير: رقم ولي الأمر غير مسجل.'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('لا يمكن إرسال التقرير: رقم ولي الأمر غير مسجل.'),
        findsOneWidget,
      );
      expect(launched, isEmpty);
    });

    testWidgets('an unusable parent number disables the button and says why', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final launched = <Uri>[];
      await tester.pumpWidget(
        _page(
          profile: _profile(parentPhone: '0100'),
          launched: launched,
        ),
      );
      await tester.pumpAndSettle();

      final button = tester.widget<FilledButton>(
        find.byKey(const Key('student-profile-whatsapp')),
      );
      expect(button.onPressed, isNull);
      await tester.scrollUntilVisible(
        find.text('لا يمكن إرسال التقرير: رقم ولي الأمر غير صحيح (0100).'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('لا يمكن إرسال التقرير: رقم ولي الأمر غير صحيح (0100).'),
        findsOneWidget,
      );
      expect(launched, isEmpty);
    });

    testWidgets('an empty profile still renders every section', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final launched = <Uri>[];
      await tester.pumpWidget(
        _page(
          profile: _profile(
            lectures: const [],
            watchRecords: const [],
            submissions: const [],
            xp: XpSummary.empty,
            assessments: const [],
            attendanceRecords: const [],
          ),
          launched: launched,
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('لا توجد محاضرات لصف هذا الطالب بعد.'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('لا توجد محاضرات لصف هذا الطالب بعد.'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('النشاط'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('النشاط'), findsOneWidget);
    });

    for (final dark in [false, true]) {
      testWidgets('golden student profile ${dark ? 'dark' : 'light'}', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(800, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          _page(
            profile: _profile(),
            launched: [],
            theme: dark ? AppTheme.dark : AppTheme.light,
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(TeacherStudentProfilePage),
          matchesGoldenFile(
            'goldens/teacher_student_profile_${dark ? 'dark' : 'light'}.png',
          ),
        );
      });
    }

    testWidgets('no lateness wording anywhere on the screen', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final launched = <Uri>[];
      await tester.pumpWidget(_page(profile: _profile(), launched: launched));
      await tester.pumpAndSettle();
      // Walk the whole list so every section is built at least once.
      for (var step = 0; step < 6; step++) {
        await tester.drag(find.byType(ListView), const Offset(0, -500));
        await tester.pumpAndSettle();
      }
      for (final word in ['تأخر', 'متأخر', 'تأخير']) {
        expect(find.textContaining(word), findsNothing);
      }
    });
  });
}
