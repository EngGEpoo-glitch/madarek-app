import '../../../../core/error/failures.dart';
import '../../domain/repositories/student_profile_repository.dart';
import '../../domain/student_profile.dart';

/// In-memory profiles for mock mode and widget tests.
class MockStudentProfileRepository implements StudentProfileRepository {
  const MockStudentProfileRepository({Map<String, StudentProfile>? profiles})
    : _profiles = profiles ?? const {};

  final Map<String, StudentProfile> _profiles;

  @override
  Future<StudentProfile> getStudentProfile(String studentId) async {
    final profile = _profiles[studentId];
    if (profile == null) {
      throw const AppFailure('هذا الطالب ليس من طلابك.');
    }
    return profile;
  }
}
