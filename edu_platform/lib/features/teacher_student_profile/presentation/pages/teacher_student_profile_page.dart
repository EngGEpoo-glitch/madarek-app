import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/providers/auth_provider.dart';
import '../../../../core/theme/borhan_theme.dart';
import '../../../../core/widgets/app_message.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_view.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../../../../shared/utils/date_label.dart';
import '../../../reports/presentation/providers/parent_reports_providers.dart';
import '../../../teacher_tracking/domain/lecture_tracking.dart';
import '../../domain/student_profile.dart';
import '../providers/student_profile_providers.dart';

/// One student's profile for their teacher: how much of each lecture they
/// watched, how many lectures they attended and finished, their quiz, exam
/// and homework grades, and their activity, all from data the app already
/// stores.
///
/// The WhatsApp button opens the parent's chat with a ready report the
/// teacher reviews and sends themselves; the app never sends it. When no
/// usable parent number is stored the button stays disabled and says why,
/// instead of opening a chat with the wrong person.
class TeacherStudentProfilePage extends ConsumerWidget {
  const TeacherStudentProfilePage({super.key, required this.studentId});

  final String studentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(studentProfileProvider(studentId));
    return RoleDashboard(
      role: UserRole.teacher,
      child: profile.when(
        loading: () => const LoadingView(),
        error: (error, stackTrace) => ErrorView(
          message: error is AppFailure
              ? error.message
              : 'تعذر تحميل ملف الطالب.',
          onRetry: () => ref.invalidate(studentProfileProvider(studentId)),
        ),
        data: (data) => _ProfileBody(profile: data),
      ),
    );
  }
}

class _ProfileBody extends ConsumerStatefulWidget {
  const _ProfileBody({required this.profile});

  final StudentProfile profile;

  @override
  ConsumerState<_ProfileBody> createState() => _ProfileBodyState();
}

class _ProfileBodyState extends ConsumerState<_ProfileBody> {
  bool _opening = false;

  StudentProfile get profile => widget.profile;

  Future<void> _openWhatsapp() async {
    final number = profile.student.whatsappNumber;
    if (number == null || _opening) return;
    final report = StudentProfileParentReport(
      profile: profile,
      teacherName: ref.read(authControllerProvider)?.name,
    );
    setState(() => _opening = true);
    try {
      final opened = await ref.read(externalLauncherProvider)(
        report.whatsappUri(number),
      );
      if (!mounted) return;
      if (!opened) {
        showAppMessage(context, 'تعذر فتح واتساب على هذا الجهاز.');
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  String? _phoneProblem() {
    final raw = profile.student.parentPhone.trim();
    if (raw.isEmpty) {
      return 'لا يمكن إرسال التقرير: رقم ولي الأمر غير مسجل.';
    }
    if (profile.student.whatsappNumber == null) {
      return 'لا يمكن إرسال التقرير: رقم ولي الأمر غير صحيح ($raw).';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    final student = profile.student;
    final number = student.whatsappNumber;
    final phoneProblem = _phoneProblem();
    final lastActivity = profile.lastActivityAt;
    final countedAverage = profile.countedAverageFraction;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const Key('student-profile-back'),
            onPressed: () {
              try {
                context.go('/teacher/students');
              } on GoError {
                // Mounted without a router (tests and previews): stay here.
                return;
              }
            },
            icon: const Icon(Icons.arrow_back_rounded),
            label: const Text('رجوع لطلابي'),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            CircleAvatar(
              backgroundColor: colors.blueSoft,
              child: Icon(Icons.person_rounded, color: colors.blue),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    student.name,
                    style: BorhanType.screenTitle.copyWith(color: colors.ink),
                  ),
                  Text(
                    'الصف ${student.grade} · ملف الطالب',
                    style: BorhanType.bodySmall.copyWith(color: colors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        // The three headline numbers of the approved preview, one row.
        Row(
          children: [
            Expanded(
              child: _StatBox(
                icon: Icons.how_to_reg_outlined,
                label: 'حضر',
                value: '${profile.presentCount} من ${profile.totalLectures}',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatBox(
                icon: Icons.star_rounded,
                label: 'قفّل الدرجة',
                value: '${profile.fullMarksCount}',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatBox(
                icon: Icons.hourglass_empty_rounded,
                label: 'تسليمات ناقصة',
                value: '${profile.missingSubmissionsCount}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _SummaryChip(
              icon: Icons.check_circle_outline_rounded,
              label: 'أكمل',
              value: '${profile.completedCount} محاضرة',
            ),
            _SummaryChip(
              icon: Icons.visibility_outlined,
              label: 'متوسط المشاهدة',
              value: '${profile.averageWatchPercentLabel}٪',
            ),
            _SummaryChip(
              icon: Icons.stars_outlined,
              label: 'نقاط الخبرة',
              value: '${profile.xp.total} · المستوى ${profile.xp.level}',
            ),
            if (countedAverage != null)
              _SummaryChip(
                icon: Icons.emoji_events_outlined,
                label: 'متوسط الامتحانات والواجبات',
                value: '${(countedAverage * 100).round()}٪',
              ),
            _SummaryChip(
              icon: Icons.bolt_outlined,
              label: 'آخر نشاط',
              value: lastActivity == null
                  ? 'لا نشاط مسجّل بعد'
                  : formatDateTimeAr(lastActivity),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const Key('student-profile-whatsapp'),
          onPressed: number == null || _opening ? null : _openWhatsapp,
          icon: _opening
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.chat_outlined),
          label: Text(
            _opening ? 'جارٍ فتح واتساب...' : 'تقرير ولي الأمر على واتساب',
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'هيتفتح واتساب برسالة جاهزة تراجعها وتبعتها بنفسك.',
          style: BorhanType.secondary.copyWith(color: colors.muted),
        ),
        if (phoneProblem != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 16,
                color: colors.goldDeep,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  phoneProblem,
                  style: BorhanType.secondary.copyWith(color: colors.goldDeep),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 24),
        const _SectionTitle('المحاضرات والدرجات والحضور'),
        const SizedBox(height: 8),
        if (profile.entries.isEmpty)
          const _EmptyLine('لا توجد محاضرات لصف هذا الطالب بعد.')
        else
          for (final card in profile.lectureCards) _LectureCard(card: card),
        const SizedBox(height: 24),
        const _SectionTitle('النشاط'),
        const SizedBox(height: 8),
        _EmptyLine(
          'سلّم ${profile.submissions.length} اختبارًا وواجبًا، '
          'وجمع ${profile.xp.total} نقطة خبرة '
          '(${profile.xp.lectureAwards} من المحاضرات و'
          '${profile.xp.quizAwards} من الاختبارات).'
          '${lastActivity == null ? '' : ' آخر نشاط مسجّل: ${formatDateTimeAr(lastActivity)}.'}',
        ),
      ],
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: colors.card,
        border: Border.all(color: colors.hairline),
        borderRadius: BorderRadius.circular(BorhanRadius.tile),
      ),
      child: Column(
        children: [
          Icon(icon, size: 20, color: colors.goldDeep),
          const SizedBox(height: 4),
          Text(value, style: BorhanType.body.copyWith(color: colors.ink)),
          Text(
            label,
            textAlign: TextAlign.center,
            style: BorhanType.caption.copyWith(color: colors.muted),
          ),
        ],
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.card,
        border: Border.all(color: colors.hairline),
        borderRadius: BorderRadius.circular(BorhanRadius.tile),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: colors.blue),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: BorhanType.caption.copyWith(color: colors.muted),
                ),
                Text(
                  value,
                  style: BorhanType.bodySmall.copyWith(color: colors.ink),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: BorhanType.cardTitle.copyWith(color: BorhanColors.of(context).ink),
  );
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: BorhanType.bodySmall.copyWith(color: BorhanColors.of(context).muted),
  );
}

/// One lecture card: its name, watch progress, a row per assessment that
/// exists on it (شريط + درجة/نهائية + شارة قفّل ذهبية), and attendance.
class _LectureCard extends StatelessWidget {
  const _LectureCard({required this.card});

  final LectureProfileCard card;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    final entry = card.entry;
    final lastWatched = entry.lastWatchedAt;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    entry.lecture.title,
                    style: BorhanType.body.copyWith(color: colors.ink),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${entry.watchedPercentLabel}٪',
                  key: Key('lecture-watch-${entry.lecture.id}'),
                  style: BorhanType.body.copyWith(
                    color: entry.completed ? colors.success : colors.blue,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(BorhanRadius.pill),
              child: LinearProgressIndicator(
                value: entry.watchedFraction,
                minHeight: 8,
                backgroundColor: colors.inset,
                color: entry.completed ? colors.success : colors.blue,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              entry.completed
                  ? 'أكمل المحاضرة'
                  : entry.attended
                  ? 'بدأ المشاهدة'
                  : 'لم يبدأ المشاهدة بعد',
              style: BorhanType.secondary.copyWith(color: colors.muted),
            ),
            if (lastWatched != null)
              Text(
                'آخر مشاهدة: ${formatDateTimeAr(lastWatched)}',
                style: BorhanType.secondary.copyWith(color: colors.faint),
              ),
            if (card.rows.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final row in card.rows) _AssessmentRow(row: row),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  card.isPresent
                      ? Icons.check_circle_rounded
                      : Icons.hourglass_empty_rounded,
                  size: 18,
                  color: card.isPresent ? colors.success : colors.muted,
                ),
                const SizedBox(width: 6),
                Text(
                  card.isPresent
                      ? 'حضر • ${card.attendanceRecord!.centerName}'
                      : card.joinedAfterLecture
                      ? 'انضم بعد المحاضرة دي'
                      : 'لسه ما حضرش',
                  style: BorhanType.bodySmall.copyWith(
                    color: card.isPresent ? colors.success : colors.muted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AssessmentRow extends StatelessWidget {
  const _AssessmentRow({required this.row});

  final LectureAssessmentRow row;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    final assessment = row.assessment;
    final submission = row.submission;
    final fullMarks = row.state == TrackingState.fullMarks;
    final scoreText = switch (row.state) {
      TrackingState.fullMarks || TrackingState.submitted =>
        '${submission!.score} من ${assessment.totalScore}',
      TrackingState.ungraded => 'سلّم • قيد التصحيح',
      TrackingState.missing => 'لسه ما سلّمش',
      TrackingState.joinedLate => 'انضم بعد نزولها',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                assessment.type.label,
                style: BorhanType.bodySmall.copyWith(color: colors.ink),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  assessment.title,
                  overflow: TextOverflow.ellipsis,
                  style: BorhanType.secondary.copyWith(color: colors.muted),
                ),
              ),
              if (fullMarks)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.gold.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(BorhanRadius.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.star_rounded,
                        size: 14,
                        color: colors.goldDeep,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'قفّل الدرجة',
                        style: BorhanType.caption.copyWith(
                          color: colors.goldDeep,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(BorhanRadius.pill),
                  child: LinearProgressIndicator(
                    value: row.scoreFraction,
                    minHeight: 6,
                    backgroundColor: colors.inset,
                    color: fullMarks ? colors.gold : colors.blue,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                scoreText,
                style: BorhanType.bodySmall.copyWith(
                  color: fullMarks
                      ? colors.goldDeep
                      : submission?.score != null
                      ? colors.blue
                      : colors.muted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
