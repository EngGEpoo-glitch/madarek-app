import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/exam_exit_repository.dart';

typedef ExamExitQuery = ({String studentId, String quizId});

/// How many times this student left this quiz, for the teacher's screen.
///
/// Null means the records could not be read, which the screen shows differently
/// from zero: "could not load" and "did not leave" are different answers.
final examExitCountProvider = FutureProvider.family<int?, ExamExitQuery>((
  ref,
  query,
) async {
  try {
    return await ref
        .watch(examExitRepositoryProvider)
        .countExits(studentId: query.studentId, quizId: query.quizId);
  } catch (_) {
    // A teacher's screen must not crash because one read failed, and a failed
    // read is reported as unknown, never as a clean exam.
    return null;
  }
});
