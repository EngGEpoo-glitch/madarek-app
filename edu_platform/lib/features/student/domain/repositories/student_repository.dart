import '../models/student_profile.dart';

abstract interface class StudentRepository {
  Future<List<int>> getAllowedGradesForCode(String code);

  Future<String> register({
    required String code,
    required String name,
    required String parentPhone,
    required int grade,
  });

  Future<StudentProfile> getCurrentStudent();
}
