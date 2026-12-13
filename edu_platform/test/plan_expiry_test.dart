import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/student/data/repositories/mock_student_repository.dart';
import 'package:madarek/features/student/domain/models/student_profile.dart';
import 'package:madarek/features/student/presentation/providers/student_providers.dart';
import 'package:madarek/features/student/presentation/widgets/plan_banner.dart';

class _RenewingRepository extends MockStudentRepository {
  final codes = <String>[];

  @override
  Future<DateTime> renewPlan({required String code}) async {
    codes.add(code);
    return DateTime(2027, 1, 12);
  }
}

Widget _page(_RenewingRepository repository) => ProviderScope(
  overrides: [studentRepositoryProvider.overrideWithValue(repository)],
  child: MaterialApp(
    theme: AppTheme.light,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: Scaffold(body: PlanBanner(endsAt: DateTime(2026, 12, 1))),
  ),
);

void main() {
  test('a profile without a date has not ended, one in the past has', () {
    const withoutDate = StudentProfile(
      id: 's1',
      name: 'طالب',
      teacherId: 't1',
      grade: 3,
      parentPhone: '0100',
    );
    final ended = StudentProfile(
      id: 's1',
      name: 'طالب',
      teacherId: 't1',
      grade: 3,
      parentPhone: '0100',
      subscriptionEndsAt: DateTime.now().subtract(const Duration(days: 1)),
    );
    final running = StudentProfile(
      id: 's1',
      name: 'طالب',
      teacherId: 't1',
      grade: 3,
      parentPhone: '0100',
      subscriptionEndsAt: DateTime.now().add(const Duration(days: 1)),
    );

    expect(withoutDate.planEnded, isFalse);
    expect(ended.planEnded, isTrue);
    expect(running.planEnded, isFalse);
  });

  testWidgets('the banner says when the plan ended and takes a code', (
    WidgetTester tester,
  ) async {
    final repository = _RenewingRepository();
    await tester.pumpWidget(_page(repository));
    await tester.pumpAndSettle();

    // It says what ran out, not just that something did.
    expect(find.text('الباقة انتهت في 1/12/2026.'), findsOneWidget);
    expect(
      find.textContaining('المحاضرات اللي فتحتها قبل كده لسه متاحة'),
      findsOneWidget,
    );

    await tester.enterText(find.byKey(const Key('renewal-code')), 'RENEW123');
    await tester.tap(find.byKey(const Key('renew-plan')));
    await tester.pumpAndSettle();

    expect(repository.codes, ['RENEW123']);
    expect(find.textContaining('تم تجديد الباقة لحد 12/1/2027'), findsOneWidget);
  });
}
