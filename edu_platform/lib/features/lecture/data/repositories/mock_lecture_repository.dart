import '../../../../core/error/failures.dart';
import '../../../../shared/data/mock_data.dart';
import '../../../../shared/models/lecture.dart';
import '../../domain/lecture_page.dart';
import '../../domain/repositories/lecture_repository.dart';

class MockLectureRepository implements LectureRepository {
  @override
  Future<AppResult<List<Lecture>>> getLectures() async {
    return AppSuccess(List<Lecture>.unmodifiable(MockData.lectures));
  }

  @override
  Future<AppResult<LecturePage>> getLecturePage({
    Lecture? after,
    int limit = 20,
  }) async {
    final start = after == null
        ? 0
        : MockData.lectures.indexWhere((lecture) => lecture.id == after.id) + 1;
    final rest = MockData.lectures.skip(start).toList();
    return AppSuccess(LecturePage.from(rest.take(limit + 1).toList(), limit));
  }

  @override
  Future<AppResult<void>> updateLectureTitle({
    required String lectureId,
    required String title,
  }) async => const AppSuccess(null);
}
