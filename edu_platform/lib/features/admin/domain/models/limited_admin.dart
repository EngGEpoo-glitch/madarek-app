/// One limited admin as the owner sees them. The login code itself is
/// never carried here: it is the account's password, and the list screen
/// has no reason to hold it after creation.
class LimitedAdminProfile {
  const LimitedAdminProfile({
    required this.id,
    required this.name,
    required this.isActive,
  });

  final String id;
  final String name;

  /// False while the owner has suspended this admin. A suspended admin's
  /// code stops working at sign-in and every rule refuses them.
  final bool isActive;

  LimitedAdminProfile copyWith({bool? isActive}) => LimitedAdminProfile(
    id: id,
    name: name,
    isActive: isActive ?? this.isActive,
  );
}

/// What a renewal by code actually renewed. No student data rides along:
/// the limited admin entered a code and learns only that it worked.
enum RenewalByCodeKind {
  /// A used student code: the student's plan moved one month.
  studentPlan,

  /// An unused code from a teacher's batch: the code's own validity moved
  /// one month, so it can still be sold and activated.
  teacherCode,
}

class RenewalByCodeOutcome {
  const RenewalByCodeOutcome(this.kind);

  final RenewalByCodeKind kind;
}
