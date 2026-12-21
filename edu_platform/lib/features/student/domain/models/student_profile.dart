class StudentProfile {
  const StudentProfile({
    required this.id,
    required this.name,
    required this.teacherId,
    required this.grade,
    required this.parentPhone,
    this.subscriptionEndsAt,
    this.subject = '',
    this.activationCode,
  });

  final String id;
  final String name;
  final String teacherId;
  final int grade;
  final String parentPhone;

  /// The subject the student's teacher teaches (رياضيات، فيزياء...), from the
  /// teacher's own record. Empty until the admin sets it.
  final String subject;

  /// The student's own activation code, read from the student document the
  /// app already loads. It exists for one surface only: the moving
  /// watermark over a YouTube lecture, which carries the code and never
  /// the student's name. Null on a legacy account whose document has no
  /// code stamped on it; the watermark then shows a brand fallback.
  final String? activationCode;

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
