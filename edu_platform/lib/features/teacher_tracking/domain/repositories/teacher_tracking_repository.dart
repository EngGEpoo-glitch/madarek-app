import '../lecture_tracking.dart';

/// One lecture's assessments and hand-ins, for the signed-in teacher.
///
/// Implementations must scope every read to the signed-in teacher; the
/// Firestore rules refuse the same reads for anyone else, so tracking can
/// never become a way to look at another teacher's students or work.
abstract interface class TeacherTrackingRepository {
  Future<LectureTrackingData> getLectureTracking(String lectureId);
}
