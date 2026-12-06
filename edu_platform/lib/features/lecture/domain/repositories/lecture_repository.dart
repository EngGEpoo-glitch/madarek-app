import '../../../../core/error/failures.dart';
import '../../../../shared/models/lecture.dart';

abstract interface class LectureRepository {
  Future<AppResult<List<Lecture>>> getLectures();
}
