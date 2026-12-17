import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/providers/auth_provider.dart';
import 'package:madarek/core/providers/lecture_content_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/celebration/data/celebration_seen_store.dart';
import 'package:madarek/features/celebration/domain/full_marks.dart';
import 'package:madarek/features/celebration/presentation/providers/celebration_providers.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_content_repository.dart';
import 'package:madarek/features/student/presentation/pages/student_results_page.dart';
import 'package:madarek/shared/models/app_user.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';
import 'package:madarek/shared/models/quiz_result.dart';

class _ResultsRepository extends MockLectureContentRepository {
  _ResultsRepository(this.results);

  final List<QuizResult> results;

  @override
  Future<List<QuizResult>> getStudentQuizResults() async => results;
}

QuizResult _result({
  required String id,
  int? score,
  int totalScore = 10,
  DateTime? submittedAt,
}) => QuizResult(
  id: id,
  quizId: 'quiz-$id',
  lectureId: 'lecture-1',
  quizTitle: 'امتحان الوحدة الأولى',
  type: QuizType.exam,
  totalScore: totalScore,
  score: score,
  submittedAt: submittedAt ?? DateTime(2026, 12, 1),
);

Widget _page({
  required List<QuizResult> results,
  required CelebrationSeenStore store,
}) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(MockAuthRepository()),
    authControllerProvider.overrideWith(
      (ref) => AuthController(MockAuthRepository())
        ..syncUser(
          AppUser(id: 'student-001', name: 'سارة أحمد', role: UserRole.student),
        ),
    ),
    lectureContentRepositoryProvider.overrideWithValue(
      _ResultsRepository(results),
    ),
    celebrationSeenStoreProvider.overrideWithValue(store),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: const StudentResultsPage(),
  ),
);

void main() {
  group('picking the result to celebrate', () {
    test('the newest unseen full mark is the one', () {
      final results = [
        _result(id: 'old', score: 10, submittedAt: DateTime(2026, 11, 1)),
        _result(id: 'new', score: 10, submittedAt: DateTime(2026, 12, 1)),
        _result(id: 'mid', score: 10, submittedAt: DateTime(2026, 11, 20)),
      ];
      expect(firstUnseenFullMark(results, const {})?.id, 'new');
    });

    test('a result already celebrated is skipped', () {
      final results = [
        _result(id: 'new', score: 10, submittedAt: DateTime(2026, 12, 1)),
        _result(id: 'old', score: 10, submittedAt: DateTime(2026, 11, 1)),
      ];
      expect(firstUnseenFullMark(results, const {'new'})?.id, 'old');
      expect(firstUnseenFullMark(results, const {'new', 'old'}), isNull);
    });

    test('a mark short of full never celebrates', () {
      final results = [_result(id: 'a', score: 9), _result(id: 'b', score: 0)];
      expect(firstUnseenFullMark(results, const {}), isNull);
    });

    test('a result still waiting for the teacher never celebrates', () {
      final results = [_result(id: 'a', score: null)];
      expect(firstUnseenFullMark(results, const {}), isNull);
    });

    test('a full mark on an assessment worth nothing never celebrates', () {
      final results = [_result(id: 'a', score: 0, totalScore: 0)];
      expect(firstUnseenFullMark(results, const {}), isNull);
    });
  });

  group('the remembered ids', () {
    test('an id survives being written and read back', () async {
      final directory = await Directory.systemTemp.createTemp('celebrated');
      addTearDown(() => directory.delete(recursive: true));
      final store = FileCelebrationSeenStore(
        directory: () async => directory,
      );

      expect(await store.seenIds(), isEmpty);
      await store.markSeen('result-1');
      expect(await store.seenIds(), {'result-1'});

      final reopened = FileCelebrationSeenStore(
        directory: () async => directory,
      );
      expect(await reopened.seenIds(), {'result-1'});
    });

    test('a broken file is treated as nothing remembered', () async {
      final directory = await Directory.systemTemp.createTemp('celebrated');
      addTearDown(() => directory.delete(recursive: true));
      File('${directory.path}/celebrated_results.json')
          .writeAsStringSync('{not json');

      final store = FileCelebrationSeenStore(
        directory: () async => directory,
      );
      expect(await store.seenIds(), isEmpty);
      await store.markSeen('result-1');
      expect(await store.seenIds(), {'result-1'});
    });

    test('the list does not grow without end', () async {
      final directory = await Directory.systemTemp.createTemp('celebrated');
      addTearDown(() => directory.delete(recursive: true));
      final store = FileCelebrationSeenStore(
        directory: () async => directory,
      );

      for (var index = 0; index < FileCelebrationSeenStore.maxRemembered + 5; index++) {
        await store.markSeen('result-$index');
      }
      final seen = await store.seenIds();
      expect(seen.length, FileCelebrationSeenStore.maxRemembered);
      expect(seen.contains('result-0'), isFalse);
      expect(
        seen.contains('result-${FileCelebrationSeenStore.maxRemembered + 4}'),
        isTrue,
      );
    });
  });

  group('the results screen', () {
    testWidgets('a graded full mark celebrates', (tester) async {
      await tester.pumpWidget(
        _page(
          results: [_result(id: 'sub-1', score: 10)],
          store: MemoryCelebrationSeenStore(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('العلامة الكاملة'), findsOneWidget);
      // The celebration pill sits over the list, and the row underneath shows
      // the same grade, so both carry it.
      expect(find.text('10 من 10'), findsNWidgets(2));
    });

    testWidgets('it is remembered, so opening the screen again is quiet', (
      tester,
    ) async {
      final store = MemoryCelebrationSeenStore();
      await tester.pumpWidget(
        _page(results: [_result(id: 'sub-1', score: 10)], store: store),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('full-marks-done')));
      await tester.pumpAndSettle();
      expect(find.text('العلامة الكاملة'), findsNothing);
      expect(await store.seenIds(), {'sub-1'});

      // Same device, opened again.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        _page(results: [_result(id: 'sub-1', score: 10)], store: store),
      );
      await tester.pumpAndSettle();
      expect(find.text('العلامة الكاملة'), findsNothing);
      // Page title plus the bottom-navigation destination.
      expect(find.text('نتائجي'), findsNWidgets(2));
    });

    testWidgets('a mark short of full shows the list and nothing else', (
      tester,
    ) async {
      await tester.pumpWidget(
        _page(
          results: [_result(id: 'sub-1', score: 9)],
          store: MemoryCelebrationSeenStore(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('العلامة الكاملة'), findsNothing);
      // Page title plus the bottom-navigation destination.
      expect(find.text('نتائجي'), findsNWidgets(2));
      expect(find.text('9 من 10'), findsOneWidget);
    });

    testWidgets('a result still waiting for the teacher is quiet', (
      tester,
    ) async {
      await tester.pumpWidget(
        _page(
          results: [_result(id: 'sub-1', score: null)],
          store: MemoryCelebrationSeenStore(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('العلامة الكاملة'), findsNothing);
      expect(find.text('قيد التصحيح'), findsOneWidget);
    });
  });
}
