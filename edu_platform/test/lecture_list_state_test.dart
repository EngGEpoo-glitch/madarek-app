// The lectures list: separate numbered units, sequential progression —
// a lecture opens only when the one before it is finished past 70% in its
// quiz, or 80% watched with no quiz. States: خلصت / دورك / مقفولة.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:madarek/core/providers/lecture_content_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_content_repository.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_repository.dart';
import 'package:madarek/features/lecture/domain/lecture_list_state.dart';
import 'package:madarek/features/student/data/repositories/mock_student_repository.dart';
import 'package:madarek/features/student/presentation/pages/student_dashboard.dart';
import 'package:madarek/features/student/presentation/providers/student_providers.dart';
import 'package:madarek/shared/models/lecture.dart';
import 'package:madarek/shared/models/lecture_progress.dart';

Lecture _lecture(String id, {bool hasQuiz = false}) =>
    Lecture(id: id, title: 'محاضرة $id', grade: 3, hasQuiz: hasQuiz);

LectureProgress _progress(String id, double watched, {bool done = false}) =>
    LectureProgress(
      lectureId: id,
      watchedPercent: watched,
      lastPositionSeconds: 0,
      durationSeconds: 100,
      completed: done,
    );

void main() {
  group('lecture list states', () {
    test('first is current, the rest locked until it is finished', () {
      final entries = lectureListEntries(
        lectures: [_lecture('a'), _lecture('b'), _lecture('c')],
        progress: const {},
        passedGateLectureIds: const {},
      );
      expect(entries.map((e) => e.number), [1, 2, 3]);
      expect(entries.map((e) => e.state), [
        LectureListState.current,
        LectureListState.locked,
        LectureListState.locked,
      ]);
      expect(entries[1].subtitle, contains('اخلص المحاضرة اللي قبلي الأول'));
      expect(entries[1].subtitle, contains('80٪'));
    });

    test('no quiz: 80% watched finishes it and opens the next', () {
      final entries = lectureListEntries(
        lectures: [_lecture('a'), _lecture('b'), _lecture('c')],
        progress: {'a': _progress('a', 0.8)},
        passedGateLectureIds: const {},
      );
      expect(entries.map((e) => e.state), [
        LectureListState.done,
        LectureListState.current,
        LectureListState.locked,
      ]);
    });

    test('with a quiz, watching alone does not open the next lecture', () {
      final watchedOnly = lectureListEntries(
        lectures: [_lecture('a', hasQuiz: true), _lecture('b')],
        progress: {'a': _progress('a', 1, done: true)},
        passedGateLectureIds: const {},
      );
      // Video completed, but the quiz gate is what counts.
      expect(watchedOnly[1].state, LectureListState.locked);
      expect(watchedOnly[1].subtitle, contains('70٪'));

      final passed = lectureListEntries(
        lectures: [_lecture('a', hasQuiz: true), _lecture('b')],
        progress: {'a': _progress('a', 0.85)},
        passedGateLectureIds: const {'a'},
      );
      expect(passed.map((e) => e.state), [
        LectureListState.done,
        LectureListState.current,
      ]);
    });

    test('sequential: finishing the second does not skip the first', () {
      final entries = lectureListEntries(
        lectures: [_lecture('a'), _lecture('b'), _lecture('c')],
        progress: {'b': _progress('b', 0.9)},
        passedGateLectureIds: const {},
      );
      expect(entries[0].state, LectureListState.current);
      expect(entries[1].state, LectureListState.done);
      // c's gate is b, which is finished, so c is open too.
      expect(entries[2].isOpen, isTrue);
    });
  });

  group('lectures list widget', () {
    for (final dark in [false, true]) {
      testWidgets('units render in ${dark ? 'dark' : 'light'} mode', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(MockAuthRepository()),
              lectureRepositoryProvider.overrideWithValue(
                MockLectureRepository(),
              ),
              lectureContentRepositoryProvider.overrideWithValue(
                MockLectureContentRepository(),
              ),
              studentRepositoryProvider.overrideWithValue(
                MockStudentRepository(),
              ),
            ],
            child: MaterialApp(
              theme: dark ? BorhanTheme.dark : BorhanTheme.light,
              home: const Scaffold(body: StudentDashboard()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('▶ كمّل من حيث وقفت'), findsOneWidget);
        expect(find.text('كمّل المحاضرة ▶'), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, -420));
        await tester.pumpAndSettle();
        expect(find.text('اللي جاي عليك'), findsOneWidget);
        expect(find.text('🔓 مفتوحة'), findsWidgets);
        await tester.drag(find.byType(ListView), const Offset(0, -420));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('اخلص المحاضرة اللي قبلي الأول'),
          findsWidgets,
        );
        expect(find.byIcon(Icons.lock_rounded), findsWidgets);
      });
    }

    testWidgets('search and filters narrow the lectures', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(MockAuthRepository()),
            lectureRepositoryProvider.overrideWithValue(
              MockLectureRepository(),
            ),
            lectureContentRepositoryProvider.overrideWithValue(
              MockLectureContentRepository(),
            ),
            studentRepositoryProvider.overrideWithValue(
              MockStudentRepository(),
            ),
          ],
          child: MaterialApp(
            theme: BorhanTheme.light,
            home: const Scaffold(body: StudentDashboard()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'اسم مش موجود');
      await tester.pumpAndSettle();
      expect(find.text('🔍 مفيش محاضرة بالاسم ده'), findsOneWidget);
      await tester.ensureVisible(find.text('امسح البحث والفلتر'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('امسح البحث والفلتر'));
      await tester.pumpAndSettle();
      expect(find.text('🔍 مفيش محاضرة بالاسم ده'), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, -420));
      await tester.pumpAndSettle();
      await tester.tap(find.text('🔒 مقفولة').first);
      await tester.pumpAndSettle();
      expect(find.text('🔒 مقفولة'), findsWidgets);
    });
  });
}
