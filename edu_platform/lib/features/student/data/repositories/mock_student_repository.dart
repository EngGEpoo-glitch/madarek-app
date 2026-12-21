import '../../domain/models/student_profile.dart';
import '../../domain/repositories/student_repository.dart';

class MockStudentRepository implements StudentRepository {
  @override
  Future<List<int>> getAllowedGradesForCode(String code) async => [3];

  @override
  Future<String> register({
    required String code,
    required String name,
    required String parentPhone,
    required String recoveryEmail,
    required int grade,
    String parentPhoneCountryIso = 'EG',
  }) async => 'student-001';

  @override
  Future<DateTime> renewPlan({required String code}) async =>
      DateTime.now().add(const Duration(days: 30));

  @override
  Future<StudentProfile> getCurrentStudent() async => const StudentProfile(
    id: 'student-001',
    name: 'أحمد محمد',
    teacherId: 'teacher-001',
    grade: 3,
    parentPhone: '01000000000',
    subject: 'رياضيات',
    activationCode: 'BRHN0001',
  );
}
