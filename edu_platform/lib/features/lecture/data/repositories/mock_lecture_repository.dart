import '../../../../core/error/failures.dart';
import '../../../../shared/data/mock_data.dart';
import '../../../../shared/models/lecture.dart';
import '../../domain/repositories/lecture_repository.dart';

class MockLectureRepository implements LectureRepository {
  @override
  Future<AppResult<List<Lecture>>> getLectures() async {
    return AppSuccess(List<Lecture>.unmodifiable(MockData.lectures));
  }
}
