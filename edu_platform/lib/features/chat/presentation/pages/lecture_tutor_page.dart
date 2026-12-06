import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/lecture_content_provider.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../domain/lecture_context.dart';
import 'chat_bot_page.dart';

/// The tutor, opened from one lecture, with that lecture's content behind it.
///
/// A failed read of the lecture's questions does not close the tutor: the
/// student still gets a tutor that knows the lecture's title, and the screen
/// says the questions could not be loaded instead of pretending the lecture
/// has none.
class LectureTutorPage extends ConsumerWidget {
  const LectureTutorPage({super.key, required this.lectureId});

  final String lectureId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lecture = ref.watch(lectureByIdProvider(lectureId));
    final quizzes = ref.watch(lectureQuizzesProvider(lectureId));

    return lecture.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (error, stackTrace) => Scaffold(
        appBar: AppBar(title: const Text('اسأل المدرس الذكي')),
        body: ErrorView(
          message: error is AppFailure
              ? error.message
              : 'تعذر تحميل المحاضرة. حاول مرة أخرى.',
          onRetry: () => ref.invalidate(lectureByIdProvider(lectureId)),
        ),
      ),
      data: (lecture) => quizzes.when(
        loading: () => const Scaffold(body: LoadingView()),
        error: (error, stackTrace) => ChatBotPage(
          chatTitle: 'اسأل عن: ${lecture.title}',
          systemPrompt: lectureTutorSystemPrompt(
            buildLectureContext(lecture: lecture, quizzes: const []),
          ),
        ),
        data: (quizzes) => ChatBotPage(
          chatTitle: 'اسأل عن: ${lecture.title}',
          systemPrompt: lectureTutorSystemPrompt(
            buildLectureContext(lecture: lecture, quizzes: quizzes),
          ),
        ),
      ),
    );
  }
}
