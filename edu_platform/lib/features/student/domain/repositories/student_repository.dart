import '../models/student_profile.dart';

abstract interface class StudentRepository {
  Future<List<int>> getAllowedGradesForCode(String code);

  /// [recoveryEmail] is the address a student can be reached at when the
  /// activation code is lost. The account itself is created with a code, so the
  /// address is used to find the student for an administrator-assisted reset,
  /// not to send mail.
  Future<String> register({
    required String code,
    required String name,
    required String parentPhone,
    required String recoveryEmail,
    required int grade,
  });

  Future<StudentProfile> getCurrentStudent();
}
