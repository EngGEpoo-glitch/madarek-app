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
  final bool isActive;
  final int studentCount;

  /// The subject this teacher teaches; shown to their students.
  final String subject;

  TeacherProfile copyWith({int? studentCount}) => TeacherProfile(
    id: id,
    name: name,
    email: email,
    phone: phone,
    allowedGrades: allowedGrades,
    isActive: isActive,
    studentCount: studentCount ?? this.studentCount,
    subject: subject,
  );
}
