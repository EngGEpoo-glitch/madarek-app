class StudentProfile {
  const StudentProfile({
    required this.id,
    required this.name,
    required this.teacherId,
    required this.grade,
    required this.parentPhone,
  });

  final String id;
  final String name;
  final String teacherId;
  final int grade;
  final String parentPhone;
}
