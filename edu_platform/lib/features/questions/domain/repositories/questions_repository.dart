import '../models/student_question.dart';

abstract class QuestionsRepository {
  /// Every question addressed to the signed-in teacher, newest first.
  Future<List<StudentQuestion>> teacherQuestions();

  /// Stores the teacher's reply; the rules only accept answer, status and
  /// answeredAt on an open question of that teacher.
  Future<void> answer(String questionId, String answer);
}
