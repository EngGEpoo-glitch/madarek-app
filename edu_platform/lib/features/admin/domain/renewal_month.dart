import 'models/admin_teacher_students.dart';

/// Monthly renewal arithmetic for the admin's «المدرسين» view.
///
/// The fair rule, and the one the student-side code renewal already uses:
/// a month is added on top of whatever the student still has. A student
/// whose plan is still running is extended from their current end date, so
/// renewing early never eats paid days. A student whose plan already ended
/// is extended from today, so the month they just paid for is a full month
/// ahead of them, not partly spent in the past.
///
/// A student with no end date at all (an account that predates plans, which
/// the rules treat as paid) is never renewed: stamping an end date on them
/// would shorten an open-ended account to one month.
DateTime addOneMonth(DateTime from) {
  final year = from.month == 12 ? from.year + 1 : from.year;
  final month = from.month == 12 ? 1 : from.month + 1;
  // Clamp the day to the target month: 31 Jan renews to 28/29 Feb, never
  // spilling into March the way a naive DateTime(year, month, 31) would.
  final lastDayOfTargetMonth = DateTime(year, month + 1, 0).day;
  final day = from.day > lastDayOfTargetMonth ? lastDayOfTargetMonth : from.day;
  return DateTime(
    year,
    month,
    day,
    from.hour,
    from.minute,
    from.second,
    from.millisecond,
    from.microsecond,
  );
}

/// The new end date for [student] renewed at [now], or null when the student
/// must be left alone (no end date, or not active).
DateTime? renewalTarget(AdminStudentRow student, DateTime now) {
  final endsAt = student.subscriptionEndsAt;
  if (endsAt == null || !student.isActive) return null;
  final base = endsAt.isAfter(now) ? endsAt : now;
  return addOneMonth(base);
}

/// One planned move inside a bulk renewal.
class PlannedRenewal {
  const PlannedRenewal({
    required this.studentId,
    required this.from,
    required this.to,
  });

  final String studentId;
  final DateTime from;
  final DateTime to;
}

/// The whole plan for renewing [students] at [now]: who moves, and who is
/// skipped for which reason. Planning is separate from writing so the admin
/// confirms real numbers, and so tests can prove a bulk renewal touches
/// nothing but end dates.
class RenewalPlan {
  const RenewalPlan({
    required this.moves,
    required this.skippedNoEndDate,
    required this.skippedNotActive,
  });

  final List<PlannedRenewal> moves;
  final int skippedNoEndDate;
  final int skippedNotActive;

  RenewalOutcome get outcome => RenewalOutcome(
    renewed: moves.length,
    skippedNoEndDate: skippedNoEndDate,
    skippedNotActive: skippedNotActive,
  );
}

RenewalPlan planRenewal(List<AdminStudentRow> students, DateTime now) {
  final moves = <PlannedRenewal>[];
  var skippedNoEndDate = 0;
  var skippedNotActive = 0;
  for (final student in students) {
    if (!student.isActive) {
      skippedNotActive++;
      continue;
    }
    final endsAt = student.subscriptionEndsAt;
    if (endsAt == null) {
      skippedNoEndDate++;
      continue;
    }
    moves.add(
      PlannedRenewal(
        studentId: student.id,
        from: endsAt,
        to: renewalTarget(student, now)!,
      ),
    );
  }
  return RenewalPlan(
    moves: List.unmodifiable(moves),
    skippedNoEndDate: skippedNoEndDate,
    skippedNotActive: skippedNotActive,
  );
}
