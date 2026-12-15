import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/error/failures.dart';
import 'package:madarek/core/providers/auth_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/honor_roll/data/repositories/mock_honor_roll_repository.dart';
import 'package:madarek/features/honor_roll/domain/models/honor_roll.dart';
import 'package:madarek/features/honor_roll/domain/repositories/honor_roll_repository.dart';
import 'package:madarek/features/honor_roll/presentation/pages/honor_roll_page.dart';
import 'package:madarek/features/honor_roll/presentation/providers/honor_roll_providers.dart';
import 'package:madarek/shared/models/app_user.dart';

/// A repository that never answers, to look at the loading state.
class _PendingRepository implements HonorRollRepository {
  @override
  Future<HonorRoll> getMonthlyHonorRoll({required HonorRollMonth month}) =>
      Completer<HonorRoll>().future;
}

/// A repository that fails the way Firestore does when the read is refused.
class _FailingRepository implements HonorRollRepository {
  @override
  Future<HonorRoll> getMonthlyHonorRoll({required HonorRollMonth month}) async =>
      throw const AppFailure('تعذر تحميل لوحة الشرف.');
}

HonorRollEntry _entry(String id, String name, int points) =>
    HonorRollEntry(studentId: id, name: name, points: points);

Widget _page({
  required HonorRollRepository repository,
  DateTime? now,
}) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(MockAuthRepository()),
    authControllerProvider.overrideWith(
      (ref) => AuthController(MockAuthRepository())
        ..syncUser(
          AppUser(
            id: 'teacher-001',
            name: 'أ. منى',
            role: UserRole.teacher,
          ),
        ),
    ),
    honorRollRepositoryProvider.overrideWithValue(repository),
    honorRollClockProvider.overrideWithValue(
      () => now ?? DateTime.utc(2026, 12, 15, 10),
    ),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: const HonorRollPage(),
  ),
);

void main() {
  group('the Cairo month', () {
    test('December starts at 22:00 UTC on 30 November', () {
      final december = HonorRollMonth(2026, 12);
      expect(december.startUtc, DateTime.utc(2026, 11, 30, 22));
      expect(december.endUtc, DateTime.utc(2026, 12, 31, 22));
    });

    test('a daylight saving month starts an hour earlier in UTC', () {
      // Egypt is UTC+3 from the end of April to the end of October.
      expect(HonorRollMonth(2026, 5).startUtc, DateTime.utc(2026, 4, 30, 21));
      expect(HonorRollMonth(2026, 10).startUtc, DateTime.utc(2026, 9, 30, 21));
      expect(HonorRollMonth(2026, 11).startUtc, DateTime.utc(2026, 10, 31, 22));
    });

    test('the year rolls over at the Cairo boundary, not the UTC one', () {
      expect(HonorRollMonth(2026, 12).endUtc, HonorRollMonth(2027, 1).startUtc);
      expect(
        HonorRollMonth.forInstant(DateTime.utc(2026, 12, 31, 22)),
        HonorRollMonth(2027, 1),
      );
    });

    test('an award either side of midnight on the last day lands in the '
        'right month', () {
      final december = HonorRollMonth(2026, 12);
      // 23:59 on 30 November in Cairo.
      expect(december.contains(DateTime.utc(2026, 11, 30, 21, 59)), isFalse);
      // 00:00 on 1 December in Cairo.
      expect(december.contains(DateTime.utc(2026, 11, 30, 22)), isTrue);
      // 23:59 on 31 December in Cairo.
      expect(december.contains(DateTime.utc(2026, 12, 31, 21, 59)), isTrue);
      // 00:00 on 1 January in Cairo.
      expect(december.contains(DateTime.utc(2026, 12, 31, 22)), isFalse);
    });

    test('the month of an instant is the month on a Cairo clock', () {
      expect(
        HonorRollMonth.forInstant(DateTime.utc(2026, 11, 30, 21, 59)),
        HonorRollMonth(2026, 11),
      );
      expect(
        HonorRollMonth.forInstant(DateTime.utc(2026, 11, 30, 22, 1)),
        HonorRollMonth(2026, 12),
      );
      // A local instant is converted to UTC before the month is picked.
      expect(
        HonorRollMonth.forInstant(DateTime.utc(2026, 6, 30, 22)),
        HonorRollMonth(2026, 7),
      );
    });

    test('the label reads as the month a teacher sees', () {
      expect(HonorRollMonth(2026, 12).label, 'ديسمبر 2026');
      expect(HonorRollMonth(2026, 1).label, 'يناير 2026');
      expect(HonorRollMonth(2026, 10).label, 'أكتوبر 2026');
    });
  });

  group('the ranking', () {
    final december = HonorRollMonth(2026, 12);

    test('the most XP is first', () {
      final roll = HonorRoll.build(
        month: december,
        entries: [
          _entry('s1', 'سارة أحمد', 40),
          _entry('s2', 'محمد علي', 80),
          _entry('s3', 'مريم سيد', 60),
        ],
        classSize: 3,
      );
      expect(
        roll.entries.map((entry) => entry.name),
        ['محمد علي', 'مريم سيد', 'سارة أحمد'],
      );
    });

    test('equal points are ordered by name, the same way every time', () {
      final roll = HonorRoll.build(
        month: december,
        entries: [
          _entry('s1', 'يوسف حسن', 50),
          _entry('s2', 'مريم سيد', 50),
          _entry('s3', 'أحمد سمير', 50),
        ],
        classSize: 3,
      );
      expect(
        roll.entries.map((entry) => entry.name),
        ['أحمد سمير', 'مريم سيد', 'يوسف حسن'],
      );
    });

    test(
      'the ranking keeps everyone with XP, so a total is never contradicted',
      () {
        final roll = HonorRoll.build(
          month: december,
          entries: [
            for (var index = 1; index <= 7; index++)
              _entry('s$index', 'طالب $index', index * 10),
          ],
          classSize: 9,
        );
        // The whole month is the list; the screen only shows part at first.
        expect(roll.entries.length, 7);
        expect(roll.entries.first.points, 70);
        expect(roll.entries.last.points, 10);
        expect(roll.studentsWithXp, 7);
        expect(roll.hiddenWithXp(HonorRoll.pageSize), 2);
        expect(roll.hiddenWithXp(7), 0);
        expect(roll.classSize, 9);
      },
    );

    test('a student with no XP is not ranked and is not counted', () {
      final roll = HonorRoll.build(
        month: december,
        entries: [
          _entry('s1', 'سارة أحمد', 40),
          _entry('s2', 'كريم فؤاد', 0),
        ],
        classSize: 2,
      );
      expect(roll.entries.map((entry) => entry.name), ['سارة أحمد']);
      expect(roll.studentsWithXp, 1);
      expect(roll.isEmpty, isFalse);
    });

    test('a class with no XP at all is empty, not a list of zeros', () {
      final roll = HonorRoll.build(
        month: december,
        entries: [
          _entry('s1', 'سارة أحمد', 0),
          _entry('s2', 'كريم فؤاد', 0),
        ],
        classSize: 2,
      );
      expect(roll.isEmpty, isTrue);
      expect(roll.entries, isEmpty);
      expect(roll.studentsWithXp, 0);
    });

    test('a class of zero students is empty', () {
      final roll = HonorRoll.build(
        month: december,
        entries: const [],
        classSize: 0,
      );
      expect(roll.isEmpty, isTrue);
      expect(roll.classSize, 0);
    });
  });

  group('the demo data', () {
    test('December ranks the demo class and leaves November out', () async {
      final roll = await MockHonorRollRepository().getMonthlyHonorRoll(
        month: HonorRollMonth(2026, 12),
      );
      expect(
        roll.entries.map((entry) => '${entry.name} ${entry.points}'),
        [
          'سارة أحمد 80',
          'محمد علي 65',
          'مريم سيد 50',
          'يوسف حسن 50',
          'عمر خالد 35',
          'هدير مصطفى 15',
        ],
      );
      // هدير مصطفى earned 15 in December; her 30 from 30 November is not
      // counted, so she is sixth rather than third.
      expect(roll.studentsWithXp, 6);
      expect(roll.hiddenWithXp(HonorRoll.pageSize), 1);
    });

    test('November has its own standings', () async {
      final roll = await MockHonorRollRepository().getMonthlyHonorRoll(
        month: HonorRollMonth(2026, 11),
      );
      expect(roll.entries.single.name, 'هدير مصطفى');
      expect(roll.entries.single.points, 30);
    });
  });

  group('the screen', () {
    testWidgets('shows the five ranked students and the month', (tester) async {
      await tester.pumpWidget(
        _page(repository: MockHonorRollRepository()),
      );
      await tester.pumpAndSettle();

      expect(find.text('لوحة الشرف'), findsOneWidget);
      expect(find.text('ديسمبر 2026'), findsOneWidget);
      expect(find.byKey(const Key('honor-rank-student-001')), findsOneWidget);
      expect(find.byKey(const Key('honor-rank-student-005')), findsOneWidget);
      // Sixth place is not on the list.
      expect(find.byKey(const Key('honor-rank-student-006')), findsNothing);
      expect(find.text('سارة أحمد'), findsOneWidget);
      expect(find.text('80 نقطة خبرة'), findsOneWidget);
      // The note under the list carries the month's real total.
      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byKey(const Key('honor-roll-note')),
        300,
        scrollable: list,
      );
      expect(
        find.text('ترتيب 6 طلاب لديهم نقاط في ديسمبر 2026، من الأعلى للأقل.'),
        findsOneWidget,
      );

      // The rest of the ranking is one tap away, and it is the same list.
      final more = find.byKey(const Key('load-more-honor-roll'));
      await tester.scrollUntilVisible(more, 200, scrollable: list);
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('honor-rank-student-006')),
        300,
        scrollable: list,
      );
      expect(find.byKey(const Key('honor-rank-student-006')), findsOneWidget);
      expect(find.byKey(const Key('load-more-honor-roll')), findsNothing);
    });

    testWidgets('a short list says so instead of padding itself', (
      tester,
    ) async {
      await tester.pumpWidget(
        _page(
          repository: MockHonorRollRepository(
            awards: [
              MockXpAward(
                studentId: 'student-001',
                name: 'سارة أحمد',
                points: 30,
                awardedAt: DateTime.utc(2026, 12, 3, 9),
              ),
              MockXpAward(
                studentId: 'student-002',
                name: 'محمد علي',
                points: 20,
                awardedAt: DateTime.utc(2026, 12, 4, 9),
              ),
            ],
            classSize: 7,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Card), findsNWidgets(2));
      expect(
        find.text('طالبان فقط لديهما نقاط في ديسمبر 2026، لذلك تظهر لوحة الشرف بطالبين.'),
        findsOneWidget,
      );
    });

    testWidgets('a month nobody earned in says that, and names the month', (
      tester,
    ) async {
      await tester.pumpWidget(
        _page(
          repository: MockHonorRollRepository(awards: const [], classSize: 7),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('honor-roll-empty')), findsOneWidget);
      expect(
        find.text('لا يوجد طلاب لديهم نقاط في ديسمبر 2026 بعد'),
        findsOneWidget,
      );
      expect(find.byType(Card), findsNothing);
    });

    testWidgets('a teacher with no students is told that, not shown a blank '
        'month', (tester) async {
      await tester.pumpWidget(
        _page(
          repository: MockHonorRollRepository(awards: const [], classSize: 0),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('لا يوجد طلاب لديك بعد'), findsOneWidget);
    });

    testWidgets('it shows a spinner while the awards load', (tester) async {
      await tester.pumpWidget(_page(repository: _PendingRepository()));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byKey(const Key('honor-roll-empty')), findsNothing);
    });

    testWidgets('a refused read shows the reason and a retry', (tester) async {
      await tester.pumpWidget(_page(repository: _FailingRepository()));
      await tester.pumpAndSettle();

      expect(find.text('تعذر تحميل لوحة الشرف.'), findsOneWidget);
      expect(find.text('إعادة المحاولة'), findsOneWidget);
    });

    testWidgets('the month follows the clock, so the first of the month shows '
        'the new month', (tester) async {
      await tester.pumpWidget(
        _page(
          repository: MockHonorRollRepository(),
          now: DateTime.utc(2026, 12, 31, 22, 5),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('يناير 2027'), findsOneWidget);
      expect(find.byKey(const Key('honor-roll-empty')), findsOneWidget);
    });
  });
}
