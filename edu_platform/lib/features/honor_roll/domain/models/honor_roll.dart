/// The calendar month a honor roll covers, in Cairo time.
///
/// The app's users are in Egypt, and a month has to end when their own clocks
/// say it ends, not when UTC does. Egypt runs on UTC+2 and, since 2023, on UTC+3
/// while daylight saving is in force (the last Friday of April until the last
/// Thursday of October). Both switches happen in the last days of a month, so
/// the first day of every month is at UTC+2 except May through October, which
/// start at UTC+3. That keeps the window below exact without a time zone
/// database.
class HonorRollMonth {
  const HonorRollMonth(this.year, this.month)
    : assert(month >= 1 && month <= 12);

  /// The Cairo month [instant] falls in.
  factory HonorRollMonth.forInstant(DateTime instant) {
    final utc = instant.toUtc();
    // Cairo is UTC+2 or UTC+3, so the local month is one of these two.
    final candidates = <HonorRollMonth>{
      HonorRollMonth._fromWallClock(utc.add(const Duration(hours: 2))),
      HonorRollMonth._fromWallClock(utc.add(const Duration(hours: 3))),
    };
    for (final candidate in candidates) {
      if (candidate.contains(utc)) return candidate;
    }
    return HonorRollMonth._fromWallClock(utc.add(const Duration(hours: 2)));
  }

  factory HonorRollMonth._fromWallClock(DateTime wallClock) =>
      HonorRollMonth(wallClock.year, wallClock.month);

  static const _arabicMonths = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  final int year;
  final int month;

  /// The first instant of the month, as the UTC instant the query starts at.
  DateTime get startUtc => _startOfMonthUtc(year, month);

  /// The first instant of the next month; the query stops before it.
  DateTime get endUtc => month == 12
      ? _startOfMonthUtc(year + 1, 1)
      : _startOfMonthUtc(year, month + 1);

  /// "ديسمبر 2026".
  String get label => '${_arabicMonths[month - 1]} $year';

  bool contains(DateTime instant) {
    final utc = instant.toUtc();
    return !utc.isBefore(startUtc) && utc.isBefore(endUtc);
  }

  static DateTime _startOfMonthUtc(int year, int month) {
    // May through October are the months whose first day is in daylight time.
    final offsetHours = month >= 5 && month <= 10 ? 3 : 2;
    return DateTime.utc(year, month).subtract(Duration(hours: offsetHours));
  }

  @override
  bool operator ==(Object other) =>
      other is HonorRollMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => '$year-${month.toString().padLeft(2, '0')}';
}

/// One student's standing for a month: the XP they earned inside it.
class HonorRollEntry {
  const HonorRollEntry({
    required this.studentId,
    required this.name,
    required this.points,
  });

  final String studentId;
  final String name;
  final int points;
}

/// The top students of one teacher for one month, ranked by the XP they earned
/// during that month.
///
/// The ranking is built from the award documents themselves, which firestore
/// rules pin to a fixed value per source and never let be updated, so a place
/// on the list cannot be bought by writing a number.
class HonorRoll {
  const HonorRoll._({
    required this.month,
    required this.entries,
    required this.studentsWithXp,
    required this.classSize,
  });

  factory HonorRoll.build({
    required HonorRollMonth month,
    required Iterable<HonorRollEntry> entries,
    required int classSize,
  }) {
    final ranked = entries.where((entry) => entry.points > 0).toList()
      ..sort((left, right) {
        final byPoints = right.points.compareTo(left.points);
        if (byPoints != 0) return byPoints;
        // Equal points are ordered by name so the list reads the same every
        // time it is opened.
        return left.name.compareTo(right.name);
      });
    return HonorRoll._(
      month: month,
      entries: List.unmodifiable(ranked),
      studentsWithXp: ranked.length,
      classSize: classSize,
    );
  }

  /// How many ranked students the screen opens with. The rest are one tap
  /// away: the ranking itself is the month's whole list, so a total on screen
  /// is never contradicted by the list under it.
  static const pageSize = 5;

  final HonorRollMonth month;

  /// Every ranked student, first place first.
  final List<HonorRollEntry> entries;

  /// Every student of this teacher who earned XP in the month, including the
  /// ones that did not fit in [entries].
  final int studentsWithXp;

  /// How many students the teacher has at all, so the screen can say how much
  /// of the class the list covers.
  final int classSize;

  bool get isEmpty => entries.isEmpty;

  /// Students with XP who are below the part of the list on screen.
  int hiddenWithXp(int shown) =>
      studentsWithXp - (shown < entries.length ? shown : entries.length);
}

/// "طالب واحد", "طالبان", "7 طلاب", "12 طالبًا": the Arabic count of students.
String studentCountLabel(int count) {
  if (count == 1) return 'طالب واحد';
  if (count == 2) return 'طالبان';
  if (count >= 3 && count <= 10) return '$count طلاب';
  return '$count طالبًا';
}
