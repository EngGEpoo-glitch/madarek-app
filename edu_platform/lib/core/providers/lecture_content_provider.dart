import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/lecture/data/repositories/firestore_lecture_content_repository.dart';
import '../../features/lecture/domain/repositories/lecture_content_repository.dart';
import '../../shared/models/lecture.dart';
import '../../shared/models/lecture_file.dart';
import '../../shared/models/lecture_progress.dart';
import '../../shared/models/lecture_quiz.dart';
import '../../shared/models/quiz_result.dart';

final lectureContentRepositoryProvider = Provider<LectureContentRepository>(
  (ref) => FirestoreLectureContentRepository(),
);

final teacherAllowedGradesProvider = FutureProvider<List<int>>(
  (ref) =>
      ref.watch(lectureContentRepositoryProvider).getAllowedGradesForTeacher(),
);

final lectureByIdProvider = FutureProvider.family<Lecture, String>(
  (ref, lectureId) =>
      ref.watch(lectureContentRepositoryProvider).getLecture(lectureId),
);

final lectureFilesProvider = FutureProvider.family<List<LectureFile>, String>(
  (ref, lectureId) =>
      ref.watch(lectureContentRepositoryProvider).getFiles(lectureId),
);

final lectureQuizzesProvider = FutureProvider.family<List<LectureQuiz>, String>(
  (ref, lectureId) =>
      ref.watch(lectureContentRepositoryProvider).getQuizzes(lectureId),
);

final quizByIdProvider = FutureProvider.family<LectureQuiz, String>(
  (ref, quizId) => ref.watch(lectureContentRepositoryProvider).getQuiz(quizId),
);

final studentQuizResultsProvider = FutureProvider<List<QuizResult>>(
  (ref) => ref.watch(lectureContentRepositoryProvider).getStudentQuizResults(),
);

final passedQuizGateLectureIdsProvider = FutureProvider<Set<String>>(
  (ref) =>
      ref.watch(lectureContentRepositoryProvider).getPassedQuizGateLectureIds(),
);

/// The student's progress by lecture, read once and then kept current
/// locally: a saved baseline or completion updates the entry in memory
/// instead of invalidating the provider and re-reading the whole progress
/// collection from Firestore after every save.
class StudentLectureProgressNotifier
    extends AsyncNotifier<Map<String, LectureProgress>> {
  @override
  Future<Map<String, LectureProgress>> build() =>
      ref.watch(lectureContentRepositoryProvider).getStudentProgress();

  /// Records a progress write that just landed, without a re-read.
  void recordLocal(LectureProgress progress) {
    final current = state.asData?.value;
    if (current == null) return;
    state = AsyncData({...current, progress.lectureId: progress});
  }
}

final studentLectureProgressProvider =
    AsyncNotifierProvider<
      StudentLectureProgressNotifier,
      Map<String, LectureProgress>
    >(StudentLectureProgressNotifier.new);
