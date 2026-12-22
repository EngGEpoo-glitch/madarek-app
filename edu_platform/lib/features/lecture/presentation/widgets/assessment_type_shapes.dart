import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/borhan_theme.dart';
import '../../../../shared/models/lecture_quiz.dart';

/// The three approved shapes, one per assessment type, shared by the
/// teacher's create screen and the student's solving screen so the type
/// is recognised from the shape before a word is read:
///
///  - quiz: golden, round, a bolt in a circle, dashed gold chips;
///  - homework: a ruled notebook page, blue lines, a red margin and
///    punched holes down the side, tilted a touch;
///  - exam: navy with a double frame and a red «امتحان رسمي» stamp,
///    square corners, nothing playful.
///
/// Colours come from [BorhanColors] in both modes; the two surfaces the
/// tokens do not carry (the notebook paper and the dark navy band) use
/// the exact values of the approved preview.
abstract final class AssessmentShapes {
  /// The navy band of an exam. In light mode it is the brand blue; in
  /// dark mode the brand blue turns pale for text, so the band keeps its
  /// own deep navy from the approved preview.
  static Color examBand(BorhanTokens colors) =>
      colors.brightness == Brightness.dark
      ? const Color(0xFF1B2A4A)
      : colors.blue;

  /// The notebook paper of homework.
  static Color paper(BorhanTokens colors) =>
      colors.brightness == Brightness.dark
      ? const Color(0xFF1E2029)
      : const Color(0xFFFFFDF4);

  static LinearGradient quizGradient(BorhanTokens colors) => LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [colors.gold, colors.goldDeep],
  );

  /// Corner radius of an answer option, per type.
  static double optionRadius(QuizType type) => switch (type) {
    QuizType.quiz => BorhanRadius.pill,
    QuizType.homework => 8,
    QuizType.exam => 4,
  };

  /// The accent a type is drawn in: gold for a quiz, blue for homework,
  /// the navy band for an exam.
  static Color accent(BorhanTokens colors, QuizType type) => switch (type) {
    QuizType.quiz => colors.goldDeep,
    QuizType.homework => colors.blue,
    // The band stays navy in the dark, but a navy line on a dark card
    // disappears; foreground exam lines take the pale brand blue there.
    QuizType.exam =>
      colors.brightness == Brightness.dark ? colors.blue : examBand(colors),
  };
}

/// The red circular stamp an exam carries, tilted like a real one.
class ExamStamp extends StatelessWidget {
  const ExamStamp({super.key, this.size = 58});

  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Transform.rotate(
      angle: -12 * math.pi / 180,
      child: Container(
        key: const Key('exam-stamp'),
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: colors.danger, width: 2.5),
        ),
        child: Container(
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: colors.danger, width: 1.2),
          ),
          alignment: Alignment.center,
          child: Text(
            'امتحان\nرسمي',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.danger,
              fontSize: size * 0.19,
              fontWeight: FontWeight.w900,
              height: 1.25,
            ),
          ),
        ),
      ),
    );
  }
}

/// A ruled notebook page: blue lines, a red margin, punched holes down
/// the binding side. The child is padded clear of the margin and holes.
class NotebookPage extends StatelessWidget {
  const NotebookPage({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: AssessmentShapes.paper(colors),
        borderRadius: const BorderRadius.only(
          topRight: Radius.circular(10),
          bottomRight: Radius.circular(10),
          topLeft: Radius.circular(22),
          bottomLeft: Radius.circular(22),
        ),
        border: Border.all(color: colors.hairline),
      ),
      child: CustomPaint(
        painter: _NotebookPainter(colors),
        child: Padding(
          padding: padding ?? const EdgeInsets.fromLTRB(16, 14, 48, 14),
          child: child,
        ),
      ),
    );
  }
}

class _NotebookPainter extends CustomPainter {
  _NotebookPainter(this.colors);

  final BorhanTokens colors;

  @override
  void paint(Canvas canvas, Size size) {
    final rule = Paint()
      ..color = colors.blue.withValues(alpha: 0.16)
      ..strokeWidth = 1;
    for (var y = 28.0; y < size.height; y += 28) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), rule);
    }
    // The red margin, on the binding side. The app is RTL, so the
    // binding is the right edge and the holes sit just inside it.
    final margin = Paint()
      ..color = colors.danger.withValues(alpha: 0.45)
      ..strokeWidth = 2;
    canvas.drawLine(
      Offset(size.width - 34, 0),
      Offset(size.width - 34, size.height),
      margin,
    );
    final hole = Paint()..color = colors.pageBottom;
    for (var y = 24.0; y < size.height; y += 34) {
      canvas.drawCircle(Offset(size.width - 16, y), 6, hole);
    }
  }

  @override
  bool shouldRepaint(_NotebookPainter oldDelegate) =>
      oldDelegate.colors != colors;
}

/// The band at the top of a solving or creating screen, shaped by type:
/// a golden rounded band for a quiz, notebook paper with a dashed blue
/// edge for homework, navy with a double gold rule for an exam.
class AssessmentTypeHeader extends StatelessWidget {
  const AssessmentTypeHeader({
    super.key,
    required this.type,
    required this.title,
    required this.subtitle,
  });

  final QuizType type;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    final (Color foreground, Color subForeground) = switch (type) {
      QuizType.quiz => (colors.goldInk, colors.goldInk),
      QuizType.homework => (colors.blue, colors.muted),
      QuizType.exam => (const Color(0xFFF5F3F0), const Color(0xFFC9D8F5)),
    };
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TypeIcon(type: type, size: 46),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: BorhanType.cardTitle.copyWith(
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: foreground,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: BorhanType.secondary.copyWith(
                  fontSize: 13,
                  color: subForeground,
                ),
              ),
            ],
          ),
        ),
        if (type == QuizType.exam) const ExamStamp(size: 58),
      ],
    );
    return switch (type) {
      QuizType.quiz => Container(
        key: const Key('assessment-header-quiz'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
        decoration: BoxDecoration(
          gradient: AssessmentShapes.quizGradient(colors),
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(30),
          ),
        ),
        child: content,
      ),
      QuizType.homework => Container(
        key: const Key('assessment-header-homework'),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.blue, width: 2)),
        ),
        child: NotebookPage(
          padding: const EdgeInsets.fromLTRB(16, 14, 48, 14),
          child: content,
        ),
      ),
      QuizType.exam => Container(
        key: const Key('assessment-header-exam'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        decoration: BoxDecoration(
          color: AssessmentShapes.examBand(colors),
          border: Border(bottom: BorderSide(color: colors.gold, width: 4)),
        ),
        child: content,
      ),
    };
  }
}

/// The icon of a type in its own shape: a bolt in a golden circle, a pen
/// in a blue-outlined rounded square, a shield in a navy square.
class _TypeIcon extends StatelessWidget {
  const _TypeIcon({required this.type, required this.size});

  final QuizType type;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return switch (type) {
      QuizType.quiz => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: AssessmentShapes.quizGradient(colors),
          border: Border.all(color: colors.gold, width: 2),
        ),
        child: Icon(Icons.bolt, size: size * 0.55, color: colors.goldInk),
      ),
      QuizType.homework => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: colors.blueSoft,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.blue, width: 2),
        ),
        child: Icon(Icons.edit_outlined, size: size * 0.5, color: colors.blue),
      ),
      QuizType.exam => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AssessmentShapes.examBand(colors),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: colors.gold, width: 1.5),
        ),
        child: Icon(
          Icons.shield_outlined,
          size: size * 0.55,
          color: colors.gold,
        ),
      ),
    };
  }
}

/// The teacher's choice of type, as the three shaped cards of the
/// approved preview. When [enabled] is false (editing, where the type
/// never moves) only the chosen card is shown, locked.
class AssessmentTypeSelector extends StatelessWidget {
  const AssessmentTypeSelector({
    super.key,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
  });

  final QuizType selected;
  final ValueChanged<QuizType> onChanged;
  final bool enabled;

  static const _descriptions = {
    QuizType.quiz:
        'أسئلة سريعة بوقت قصير لكل سؤال، والنتيجة بتظهر للطالب فورًا.',
    QuizType.homework:
        'الطالب يحل في البيت على مهله، يقدر يغلط ويحاول تاني ويطلب تلميح.',
    QuizType.exam: 'رسمي ومقفول: وقت كلي، مفيش رجوع للسؤال اللي فات، والنتيجة بعد التصحيح.',
  };

  static const _tags = {
    QuizType.quiz: ['وقت لكل سؤال', 'نتيجة فورية', 'نقط وسرعة'],
    QuizType.homework: ['معاد تسليم', 'محاولات', 'تلميحات'],
    QuizType.exam: ['وقت كلي', 'محاولة واحدة', 'مفيش رجوع'],
  };

  @override
  Widget build(BuildContext context) {
    // The approved order: quiz, homework, exam.
    final types = enabled
        ? const [QuizType.quiz, QuizType.homework, QuizType.exam]
        : [selected];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final type in types) ...[
          _TypeCard(
            type: type,
            description: _descriptions[type]!,
            tags: _tags[type]!,
            selected: type == selected,
            locked: !enabled,
            onTap: enabled ? () => onChanged(type) : null,
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _TypeCard extends StatelessWidget {
  const _TypeCard({
    required this.type,
    required this.description,
    required this.tags,
    required this.selected,
    required this.locked,
    required this.onTap,
  });

  final QuizType type;
  final String description;
  final List<String> tags;
  final bool selected;
  final bool locked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    final titleColor = switch (type) {
      QuizType.quiz => colors.goldDeep,
      QuizType.homework => colors.blue,
      QuizType.exam => colors.ink,
    };
    final inner = Stack(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            type == QuizType.homework ? 52 : 18,
            18,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _TypeIcon(type: type, size: 50),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      type.label,
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w900,
                        color: titleColor,
                      ),
                    ),
                  ),
                  if (selected)
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: switch (type) {
                            QuizType.quiz => colors.gold,
                            QuizType.homework => colors.blue,
                            QuizType.exam => colors.danger,
                          },
                          borderRadius: BorderRadius.circular(
                            type == QuizType.exam ? 3 : BorhanRadius.pill,
                          ),
                        ),
                        child: Text(
                          locked ? 'النوع (مقفول)' : 'المختار',
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: type == QuizType.quiz
                                ? colors.goldInk
                                : colors.onBlue,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                description,
                style: BorhanType.bodySmall.copyWith(color: colors.muted),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final tag in tags)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(switch (type) {
                          QuizType.quiz => BorhanRadius.pill,
                          QuizType.homework => 6,
                          QuizType.exam => 3,
                        }),
                        border: Border.all(
                          color: AssessmentShapes.accent(colors, type),
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        tag,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: titleColor,
                        ),
                      ),
                    ),
                ],
              ),
              if (type == QuizType.exam) ...[
                const SizedBox(height: 10),
                const Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: ExamStamp(),
                ),
              ],
            ],
          ),
        ),
      ],
    );

    final card = switch (type) {
      QuizType.quiz => Container(
        decoration: BoxDecoration(
          color: colors.gold.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(36),
          border: Border.all(color: colors.gold, width: selected ? 3 : 2),
        ),
        child: inner,
      ),
      QuizType.homework => Transform.rotate(
        angle: selected ? 0 : -0.6 * math.pi / 180,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.only(
              topRight: Radius.circular(10),
              bottomRight: Radius.circular(10),
              topLeft: Radius.circular(22),
              bottomLeft: Radius.circular(22),
            ),
            border: Border.all(
              color: selected ? colors.blue : colors.hairline,
              width: selected ? 2.5 : 1,
            ),
          ),
          child: NotebookPage(padding: EdgeInsets.zero, child: inner),
        ),
      ),
      QuizType.exam => Container(
        margin: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: AssessmentShapes.accent(colors, QuizType.exam),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: AssessmentShapes.accent(colors, QuizType.exam),
              blurRadius: 0,
              spreadRadius: 1,
              offset: const Offset(0, 0),
            ),
          ],
        ),
        child: inner,
      ),
    };

    return Semantics(
      button: onTap != null,
      selected: selected,
      label: type.label,
      child: InkWell(
        key: Key('assessment-type-${type.value}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: card,
      ),
    );
  }
}
