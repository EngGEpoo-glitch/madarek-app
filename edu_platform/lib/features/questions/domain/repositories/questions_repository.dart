import '../../../../core/data/paged_result.dart';
import '../models/student_question.dart';

abstract class QuestionsRepository {
  /// Every question addressed to the signed-in teacher, newest first.
  Future<List<StudentQuestion>> teacherQuestions();

  /// One page of that list: open questions first, then the newest.
  ///
  /// [after] is the last question of the previous page, or null for the first.
  Future<PagedResult<StudentQuestion>> teacherQuestionsPage({
    StudentQuestion? after,
    int limit,
  });

  /// Stores the teacher's reply; the rules only accept answer, status and
  /// answeredAt on an open question of that teacher.
  Future<void> answer(String questionId, String answer);
}
