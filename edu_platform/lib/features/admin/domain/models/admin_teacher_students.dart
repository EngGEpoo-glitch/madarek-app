/// The admin's «المدرسين» view: every teacher with their students.
///
/// Deliberately carries no quiz or grade data. The admin sees who the
/// student is and when their code/plan ends; scores stay with the teacher.
/// The activation code itself is never carried either — it doubles as the
/// student's sign-in secret, so only its end date is shown or exported.
class AdminStudentRow {
  const AdminStudentRow({
    required this.id,
    required this.name,
    required this.teacherId,
    required this.grade,
    required this.parentPhone,
    required this.status,
    this.recoveryEmail = '',
    this.subscriptionEndsAt,
  });

  final String id;
  final String name;
  final String teacherId;
  final int grade;
  final String parentPhone;

  /// `active`, `archived`, or whatever an older record carries.
  final String status;
  final String recoveryEmail;

  /// When the student's plan (bought with their code) ends. Null on an
  /// account that predates plans, which the rules treat as paid — renewal
  /// must never invent an end date for those, it would shorten them.
  final DateTime? subscriptionEndsAt;

  bool get isActive => status == 'active';

  bool planEndedAt(DateTime now) {
    final endsAt = subscriptionEndsAt;
    return endsAt != null && !endsAt.isAfter(now);
  }

  AdminStudentRow copyWith({DateTime? subscriptionEndsAt}) => AdminStudentRow(
    id: id,
    name: name,
    teacherId: teacherId,
    grade: grade,
    parentPhone: parentPhone,
    status: status,
    recoveryEmail: recoveryEmail,
    subscriptionEndsAt: subscriptionEndsAt ?? this.subscriptionEndsAt,
  );
}

/// One teacher as the admin's list shows them, with the package their new
/// codes join automatically once the admin has picked it once.
class AdminTeacherSummary {
  const AdminTeacherSummary({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.isActive,
    required this.studentCount,
    this.subject = '',
    this.defaultPackageId,
  });

  final String id;
  final String name;
  final String email;
  final String phone;
  final bool isActive;
  final int studentCount;
  final String subject;

  /// The package a new code for this teacher enters automatically. Null
  /// until the admin adds the first code and picks the package once.
  final String? defaultPackageId;
}

/// What one renewal run (single student or a whole teacher) actually did.
class RenewalOutcome {
  const RenewalOutcome({
    required this.renewed,
    required this.skippedNoEndDate,
    required this.skippedNotActive,
  });

  /// Students whose end date moved one month.
  final int renewed;

  /// Students left alone because they have no end date (legacy accounts the
  /// rules treat as paid); renewing them would shorten them.
  final int skippedNoEndDate;

  /// Students left alone because they are archived/not active.
  final int skippedNotActive;
}

/// A code the admin just added for a teacher, already inside the teacher's
/// package.
class AddedTeacherCode {
  const AddedTeacherCode({
    required this.code,
    required this.teacherId,
    required this.packageId,
    required this.packageName,
  });

  final String code;
  final String teacherId;
  final String packageId;
  final String packageName;
}
