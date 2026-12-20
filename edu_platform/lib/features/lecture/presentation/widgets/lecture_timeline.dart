import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/borhan_theme.dart';
import '../../domain/lecture_timeline.dart';

/// The student's lecture as a vertical timeline (design #2 Yousef approved
/// in white and dark): one calm line, a node per step, the current step
/// open and the locked ones saying exactly why they are locked. Colors come
/// only from [BorhanColors] tokens, so both modes are the app's own theme.
class LectureTimeline extends StatelessWidget {
  const LectureTimeline({super.key, required this.steps, required this.child});

  final List<LectureTimelineStep> steps;

  /// Builds the body under a step's subtitle (the play button, the quiz
  /// tiles, the file tiles...), or null when the step needs none.
  final Widget? Function(LectureTimelineStep step) child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < steps.length; i++)
          _TimelineStepRow(
            step: steps[i],
            isLast: i == steps.length - 1,
            body: child(steps[i]),
          ),
      ],
    );
  }
}

(String, IconData) _stepTitle(LectureStepKind kind) => switch (kind) {
  LectureStepKind.video => ('مشاهدة الفيديو', Icons.play_arrow_rounded),
  LectureStepKind.quiz => ('كويز سريع', Icons.quiz_rounded),
  LectureStepKind.exam => ('امتحان المحاضرة', Icons.assignment_rounded),
  LectureStepKind.files => ('ملخص وملفات', Icons.folder_open_rounded),
  LectureStepKind.nextLecture => (
    'المحاضرة الجاية',
    Icons.arrow_forward_rounded,
  ),
};

String _stateLabel(LectureStepState state) => switch (state) {
  LectureStepState.done => 'خلصت',
  LectureStepState.current => 'دورك',
  LectureStepState.available => 'متاحة',
  LectureStepState.locked => 'مقفولة',
};

class _TimelineStepRow extends StatelessWidget {
  const _TimelineStepRow({
    required this.step,
    required this.isLast,
    required this.body,
  });

  final LectureTimelineStep step;
  final bool isLast;
  final Widget? body;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    final (title, icon) = _stepTitle(step.kind);
    final locked = step.state == LectureStepState.locked;
    final done = step.state == LectureStepState.done;
    final current = step.state == LectureStepState.current;

    final nodeColor = done
        ? colors.blue
        : current
        ? colors.gold
        : colors.inset;
    final nodeIconColor = done
        ? colors.onBlue
        : current
        ? colors.goldInk
        : colors.muted;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 40,
            child: Column(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: nodeColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: current ? colors.goldDeep : colors.hairline,
                      width: current ? 2 : 1,
                    ),
                    boxShadow: current
                        ? [
                            BoxShadow(
                              color: colors.gold.withValues(alpha: 0.35),
                              blurRadius: 0,
                              spreadRadius: 5,
                            ),
                          ]
                        : null,
                  ),
                  child: Icon(
                    done
                        ? Icons.check_rounded
                        : locked
                        ? Icons.lock_rounded
                        : icon,
                    size: 19,
                    color: nodeIconColor,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: done ? colors.blue : colors.hairline,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: BorhanSpace.md),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : BorhanSpace.lg),
              child: Container(
                padding: const EdgeInsets.all(BorhanSpace.lg),
                decoration: BoxDecoration(
                  color: colors.card,
                  borderRadius: BorderRadius.circular(BorhanRadius.card),
                  border: Border.all(
                    color: current ? colors.gold : colors.hairline,
                    width: current ? 1.5 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: BorhanType.cardTitle.copyWith(
                              color: locked ? colors.muted : colors.ink,
                            ),
                          ),
                        ),
                        _StatePill(state: step.state),
                      ],
                    ),
                    const SizedBox(height: BorhanSpace.xs),
                    Text(
                      step.subtitle,
                      style: BorhanType.secondary.copyWith(color: colors.muted),
                    ),
                    if (body != null) ...[
                      const SizedBox(height: BorhanSpace.md),
                      body!,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatePill extends StatelessWidget {
  const _StatePill({required this.state});

  final LectureStepState state;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    final (background, foreground) = switch (state) {
      LectureStepState.done => (colors.blueSoft, colors.blue),
      LectureStepState.current => (colors.gold, colors.goldInk),
      LectureStepState.available => (colors.blueSoft, colors.blue),
      LectureStepState.locked => (colors.inset, colors.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(BorhanRadius.pill),
      ),
      child: Text(
        _stateLabel(state),
        style: BorhanType.caption.copyWith(
          color: foreground,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
