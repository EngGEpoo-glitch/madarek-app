import '../../../../core/error/failures.dart';
import '../../../../shared/models/lecture.dart';
import '../lecture_page.dart';

abstract interface class LectureRepository {
  Future<AppResult<List<Lecture>>> getLectures();

  /// One page of lectures, ordered by their place in the course.
  ///
  /// [after] is the last lecture of the previous page, or null for the first.
  Future<AppResult<LecturePage>> getLecturePage({
    Lecture? after,
    int limit,
  });
}
