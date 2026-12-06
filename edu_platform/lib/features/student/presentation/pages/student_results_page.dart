import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/lecture_content_provider.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../../../../shared/models/quiz_result.dart';
import '../../../../shared/utils/score_label.dart';
import '../../../celebration/domain/full_marks.dart';
import '../../../celebration/presentation/providers/celebration_providers.dart';
import '../../../celebration/presentation/widgets/full_marks_celebration.dart';

/// Every assessment the student has handed in, with the score the app already
/// stores in Firestore, so a grade is still there after the app is closed.
///
/// A teacher-graded full mark lands here days after the hand-in, so this is
/// where the celebration for it fires: once per result, remembered on the
/// device.
class StudentResultsPage extends ConsumerStatefulWidget {
  const StudentResultsPage({super.key});

  @override
  ConsumerState<StudentResultsPage> createState() => _StudentResultsPageState();
}

class _StudentResultsPageState extends ConsumerState<StudentResultsPage> {
  bool _checkedForCelebration = false;

  @override
  Widget build(BuildContext context) {
    final results = ref.watch(studentQuizResultsProvider);
    return RoleDashboard(
      role: UserRole.student,
      child: results.when(
        loading: () => const LoadingView(),
        error: (error, stackTrace) => ErrorView(
          message: error is AppFailure ? error.message : 'تعذر تحميل نتائجك.',
          onRetry: () => ref.invalidate(studentQuizResultsProvider),
        ),
        data: (items) {
          _celebrateNewFullMark(items);
          return items.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: Text(
                      'لم تسلّم أي اختبار بعد.\n'
                      'ستظهر درجاتك هنا بعد أول تسليم.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                  itemCount: items.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Text(
                          'نتائجي',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      );
                    }
                    return _ResultTile(result: items[index - 1]);
                  },
                );
        },
      ),
    );
  }

  /// Shows the celebration for a full mark the student has not seen yet, after
  /// the frame so the list is on screen behind it.
  void _celebrateNewFullMark(List<QuizResult> items) {
    if (_checkedForCelebration) return;
    _checkedForCelebration = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final store = ref.read(celebrationSeenStoreProvider);
      final result = firstUnseenFullMark(items, await store.seenIds());
      if (result == null || !mounted) return;
      await showFullMarksCelebration(
        context,
        FullMarksAward(score: result.score!, totalScore: result.totalScore),
      );
      await store.markSeen(result.id);
    });
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({required this.result});

  final QuizResult result;

  @override
  Widget build(BuildContext context) {
    final ratio = result.ratio;
    final tint = ratio == null
        ? const Color(0xFFE49828)
        : ratio >= 0.5
        ? const Color(0xFF18A874)
        : const Color(0xFFE24B4B);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: tint.withValues(alpha: 0.12),
          child: Icon(Icons.emoji_events_rounded, color: tint),
        ),
        title: Text(
          result.quizTitle,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${result.type.label} • ${_formatDate(result.submittedAt)}',
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              result.isGraded
                  ? scoreLabel(result.score!, result.totalScore)
                  : 'قيد التصحيح',
              style: TextStyle(fontWeight: FontWeight.w800, color: tint),
            ),
            if (!result.isGraded)
              Text(
                'من ${result.totalScore}',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime? date) {
    if (date == null) return 'تاريخ غير معروف';
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }
}
