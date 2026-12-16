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

  /// Changes a lecture's title and nothing else.
  ///
  /// A typo in a title used to be permanent: the rules allowed only the video
  /// link to change, so the way out was deleting the lecture and losing its
  /// quizzes, files and progress with it.
  Future<AppResult<void>> updateLectureTitle({
    required String lectureId,
    required String title,
  });
}
