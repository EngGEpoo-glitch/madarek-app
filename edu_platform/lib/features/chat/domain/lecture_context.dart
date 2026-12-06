import '../../../shared/models/lecture.dart';
import '../../../shared/models/lecture_quiz.dart';

/// The lecture written out as text the tutor can actually use.
///
/// There is no transcript of the video, and the PDFs live in Storage, so the
/// only lecture text the device holds is the title the teacher gave the
/// lecture and the questions the teacher wrote for it. Those go into the
/// prompt, and the tutor is told to answer from them and to say plainly when
/// the lecture does not cover a question instead of inventing an answer.
///
/// The answer key never goes in: the student is the one asking.
String buildLectureContext({
  required Lecture lecture,
  required List<LectureQuiz> quizzes,
  int maxQuestions = 40,
}) {
  final buffer = StringBuffer()
    ..writeln('المحاضرة: ${lecture.title}')
    ..writeln('الصف: ${lecture.grade}');

  final questions = <String>[];
  for (final quiz in quizzes) {
    for (final question in quiz.questions) {
      if (questions.length >= maxQuestions) break;
      final options = question.options.isEmpty
          ? ''
          : ' (${question.options.join(' / ')})';
      questions.add('- ${question.text}$options');
    }
    if (questions.length >= maxQuestions) break;
  }

  if (questions.isEmpty) {
    buffer.writeln(
      'لا توجد أسئلة منشورة لهذه المحاضرة، فاعتمد على عنوان المحاضرة '
      'واطلب من الطالب توضيح ما يدرسه.',
    );
  } else {
    buffer
      ..writeln('أسئلة المحاضرة:')
      ..writeAll(questions, '\n');
  }

  return buffer.toString().trim();
}

/// The instruction the tutor runs on, with the lecture pasted underneath it.
String lectureTutorSystemPrompt(String lectureContext) =>
    '''
أنت مدرس خبير تشرح لطالب في المدرسة.
أجب من محتوى المحاضرة المرفق فقط، وبالعربية، وبأسلوب بسيط ومباشر.
لو كان السؤال خارج ما في المحاضرة، قل للطالب إن هذا الجزء غير مشروح في المحاضرة
واقترح عليه أن يسأل مدرسه، ولا تخترع إجابة.
لو احتاج الطالب خطوات حل، اشرحها خطوة خطوة.

محتوى المحاضرة:
$lectureContext''';
