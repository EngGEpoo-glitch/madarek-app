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

final studentLectureProgressProvider =
    FutureProvider<Map<String, LectureProgress>>(
      (ref) => ref.watch(lectureContentRepositoryProvider).getStudentProgress(),
    );
