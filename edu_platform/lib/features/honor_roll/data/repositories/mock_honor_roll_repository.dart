import '../../domain/models/honor_roll.dart';
import '../../domain/repositories/honor_roll_repository.dart';

/// One award in the demo data, with the instant it was earned so the month
/// window is exercised the same way Firestore exercises it.
class MockXpAward {
  const MockXpAward({
    required this.studentId,
    required this.name,
    required this.points,
    required this.awardedAt,
  });

  final String studentId;
  final String name;
  final int points;
  final DateTime awardedAt;
}

/// In-memory honor roll for mock mode and widget tests.
///
/// The demo class has seven students: five fill the list, one is tied with
/// another, one earned a little, one earned nothing, and one award sits in the
/// last minutes of November so a December list must not count it.
class MockHonorRollRepository implements HonorRollRepository {
  MockHonorRollRepository({List<MockXpAward>? awards, this.classSize = 7})
    : _awards = awards ?? _demoAwards;

  final List<MockXpAward> _awards;
  final int classSize;

  static final _demoAwards = <MockXpAward>[
    // سارة أحمد — 80
    MockXpAward(
      studentId: 'student-001',
      name: 'سارة أحمد',
      points: 30,
      awardedAt: DateTime.utc(2026, 12, 3, 9),
    ),
    MockXpAward(
      studentId: 'student-001',
      name: 'سارة أحمد',
      points: 30,
      awardedAt: DateTime.utc(2026, 12, 9, 14),
    ),
    MockXpAward(
      studentId: 'student-001',
      name: 'سارة أحمد',
      points: 20,
      awardedAt: DateTime.utc(2026, 12, 14, 18, 30),
    ),
    // محمد علي — 65
    MockXpAward(
      studentId: 'student-002',
      name: 'محمد علي',
      points: 30,
      awardedAt: DateTime.utc(2026, 12, 4, 10),
    ),
    MockXpAward(
      studentId: 'student-002',
      name: 'محمد علي',
      points: 20,
      awardedAt: DateTime.utc(2026, 12, 10, 12),
    ),
    MockXpAward(
      studentId: 'student-002',
      name: 'محمد علي',
      points: 15,
      awardedAt: DateTime.utc(2026, 12, 16, 8),
    ),
    // مريم سيد — 50, tied with يوسف حسن and first by name
    MockXpAward(
      studentId: 'student-003',
      name: 'مريم سيد',
      points: 30,
      awardedAt: DateTime.utc(2026, 12, 6, 11),
    ),
    MockXpAward(
      studentId: 'student-003',
      name: 'مريم سيد',
      points: 20,
      awardedAt: DateTime.utc(2026, 12, 12, 9),
    ),
    // يوسف حسن — 50
    MockXpAward(
      studentId: 'student-004',
      name: 'يوسف حسن',
      points: 30,
      awardedAt: DateTime.utc(2026, 12, 7, 15),
    ),
    MockXpAward(
      studentId: 'student-004',
      name: 'يوسف حسن',
      points: 20,
      awardedAt: DateTime.utc(2026, 12, 13, 17),
    ),
    // عمر خالد — 35
    MockXpAward(
      studentId: 'student-005',
      name: 'عمر خالد',
      points: 20,
      awardedAt: DateTime.utc(2026, 12, 8, 13),
    ),
    MockXpAward(
      studentId: 'student-005',
      name: 'عمر خالد',
      points: 15,
      awardedAt: DateTime.utc(2026, 12, 15, 10),
    ),
    // هدير مصطفى — 15 in December
    MockXpAward(
      studentId: 'student-006',
      name: 'هدير مصطفى',
      points: 15,
      awardedAt: DateTime.utc(2026, 12, 11, 16),
    ),
    // 23:30 on 30 November in Cairo: still November, so December leaves it out.
    MockXpAward(
      studentId: 'student-006',
      name: 'هدير مصطفى',
      points: 30,
      awardedAt: DateTime.utc(2026, 11, 30, 21, 30),
    ),
    // كريم فؤاد has no awards at all.
  ];

  @override
  Future<HonorRoll> getMonthlyHonorRoll({
    required HonorRollMonth month,
  }) async {
    final totals = <String, HonorRollEntry>{};
    for (final award in _awards) {
      if (!month.contains(award.awardedAt)) continue;
      final current = totals[award.studentId];
      totals[award.studentId] = HonorRollEntry(
        studentId: award.studentId,
        name: award.name,
        points: (current?.points ?? 0) + award.points,
      );
    }
    return HonorRoll.build(
      month: month,
      entries: totals.values,
      classSize: classSize,
    );
  }
}
