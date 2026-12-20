import '../student_profile.dart';

/// One student's profile, for their own teacher.
///
/// Implementations must refuse a student who does not belong to the signed-in
/// teacher; the Firestore rules refuse the same read on the server, so the
/// profile can never become a way to look at another teacher's students.
abstract interface class StudentProfileRepository {
  Future<StudentProfile> getStudentProfile(String studentId);
}
