class StudentProfile {
  const StudentProfile({
    required this.id,
    required this.name,
    required this.teacherId,
    required this.grade,
    required this.parentPhone,
    this.subscriptionEndsAt,
    this.subject = '',
  });

  final String id;
  final String name;
  final String teacherId;
  final int grade;
  final String parentPhone;

  /// The subject the student's teacher teaches (رياضيات، فيزياء...), from the
  /// teacher's own record. Empty until the admin sets it.
  final String subject;

  /// The date the plan was paid through. Null on an account that predates
  /// plans, which the rules treat as paid.
  final DateTime? subscriptionEndsAt;

  /// Whether the plan has ended, so the app can say so instead of showing a
  /// list that silently fails to load.
  bool get planEnded {
    final endsAt = subscriptionEndsAt;
    return endsAt != null && !endsAt.isAfter(DateTime.now());
  }
}
