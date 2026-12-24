import '../../domain/lecture_tracking.dart';
import '../../domain/repositories/teacher_tracking_repository.dart';

/// In-memory tracking for mock mode and widget tests.
class MockTeacherTrackingRepository implements TeacherTrackingRepository {
  const MockTeacherTrackingRepository({Map<String, LectureTrackingData>? data})
    : _data = data ?? const {};

  final Map<String, LectureTrackingData> _data;

  @override
  Future<LectureTrackingData> getLectureTracking(String lectureId) async =>
      _data[lectureId] ??
      const LectureTrackingData(assessments: [], submissions: []);
}
