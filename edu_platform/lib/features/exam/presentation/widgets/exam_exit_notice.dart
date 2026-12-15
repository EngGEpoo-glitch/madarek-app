import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/borhan_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/exam_exit_providers.dart';

/// One line on the teacher's grading screen: did this student leave the exam?
///
/// Three answers, deliberately distinct: a count, a clean "did not leave", and
/// "could not load" so a failed read never reads as a clean exam.
class ExamExitNotice extends ConsumerWidget {
  const ExamExitNotice({
    super.key,
    required this.studentId,
    required this.quizId,
  });

  final String studentId;
  final String quizId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(
      examExitCountProvider((studentId: studentId, quizId: quizId)),
    );
    return count.when(
      loading: () => const _NoticeLine(
        icon: Icons.hourglass_empty_rounded,
        text: 'جارٍ التحقق من سجل الخروج',
        tone: _Tone.neutral,
      ),
      error: (error, stackTrace) => const _NoticeLine(
        icon: Icons.help_outline_rounded,
        text: 'تعذر تحميل سجلات الخروج',
        tone: _Tone.neutral,
      ),
      data: (value) => switch (value) {
        null => const _NoticeLine(
          icon: Icons.help_outline_rounded,
          text: 'تعذر تحميل سجلات الخروج',
          tone: _Tone.neutral,
        ),
        0 => const _NoticeLine(
          icon: Icons.check_circle_outline_rounded,
          text: 'لم يخرج من الاختبار',
          tone: _Tone.good,
        ),
        final exits => _NoticeLine(
          icon: Icons.warning_amber_rounded,
          text: examExitLabel(exits),
          tone: _Tone.warn,
        ),
      },
    );
  }
}

/// "خرج من الاختبار" with the count in the form Arabic uses for it.
String examExitLabel(int count) {
  if (count == 1) return 'خرج من الاختبار مرة واحدة';
  if (count == 2) return 'خرج من الاختبار مرتين';
  if (count <= 10) return 'خرج من الاختبار $count مرات';
  return 'خرج من الاختبار $count مرة';
}

enum _Tone { good, warn, neutral }

class _NoticeLine extends StatelessWidget {
  const _NoticeLine({
    required this.icon,
    required this.text,
    required this.tone,
  });

  final IconData icon;
  final String text;
  final _Tone tone;

  @override
  Widget build(BuildContext context) {
    final tokens = BorhanColors.of(context);
    final color = switch (tone) {
      _Tone.good => tokens.success,
      _Tone.warn => tokens.gold,
      _Tone.neutral => tokens.muted,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
