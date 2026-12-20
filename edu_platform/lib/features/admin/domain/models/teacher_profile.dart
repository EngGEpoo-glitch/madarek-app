class TeacherProfile {
  const TeacherProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.allowedGrades,
    required this.isActive,
    required this.studentCount,
    this.subject = '',
  });

  final String id;
  final String name;
  final String email;
  final String phone;
  final List<int> allowedGrades;

  /// False when the admin archived this teacher. Archiving deletes
  /// nothing and restoring flips this back.
  final bool isActive;

  bool get isArchived => !isActive;
  final int studentCount;

  /// The subject this teacher teaches; shown to their students.
  final String subject;

  TeacherProfile copyWith({int? studentCount, bool? isActive}) =>
      TeacherProfile(
        id: id,
        name: name,
        email: email,
        phone: phone,
        allowedGrades: allowedGrades,
        isActive: isActive ?? this.isActive,
        studentCount: studentCount ?? this.studentCount,
        subject: subject,
      );
}
