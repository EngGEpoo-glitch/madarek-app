import '../../../shared/models/grading_submission.dart';
import '../../../shared/models/lecture.dart';
import '../../../shared/models/lecture_quiz.dart';
import '../../../shared/models/parent_report.dart';
import '../../../shared/models/xp_award.dart';
import '../../../shared/utils/date_label.dart';

/// How much of one lecture a student has watched, as stored on their
/// `students/{id}/progress/{lectureId}` document.
class LectureWatchRecord {
  const LectureWatchRecord({
    required this.lectureId,
    required this.watchedPercent,
    this.completed = false,
    this.updatedAt,
  });

  final String lectureId;

  /// Fraction of the video watched, 0 to 1 as the app stores it.
  final double watchedPercent;
  final bool completed;
  final DateTime? updatedAt;
}

/// One lecture of the student's grade, with that student's watch state.
class LectureWatchEntry {
  const LectureWatchEntry({required this.lecture, this.record});

  final Lecture lecture;
  final LectureWatchRecord? record;

  /// The watched fraction, always inside 0..1. A stored value outside that
  /// range (or not a number at all) is shown as the nearest honest value
  /// instead of a percentage nobody can read.
  double get watchedFraction {
    final raw = record?.watchedPercent ?? 0;
    if (raw.isNaN) return 0;
    if (raw < 0) return 0;
    if (raw > 1) return 1;
    return raw;
  }

  int get watchedPercentLabel => (watchedFraction * 100).round();

  /// The student opened this lecture and watched some of it.
  bool get attended => watchedFraction > 0;

  /// Finished by the app's own rule: the stored flag, or 80% watched, the
  /// same line that opens the quiz and the next lecture.
  bool get completed => (record?.completed ?? false) || watchedFraction >= 0.8;

  DateTime? get lastWatchedAt => record?.updatedAt;
}

/// Everything the teacher's student profile shows, built only from data the
/// app already stores: lecture progress, handed-in assessments and XP awards.
///
/// The profile reports what the student did. It never judges the student
/// against a schedule: there is no such signal in the stored data, and none
/// is invented here.
class StudentProfile {
  StudentProfile({
    required this.student,
    required List<Lecture> lectures,
    required List<LectureWatchRecord> watchRecords,
    required List<GradingSubmission> submissions,
    required this.xp,
  }) : entries = _entriesFor(student, lectures, watchRecords),
       submissions = _sortedSubmissions(submissions);

  final ParentReportStudent student;

  /// The lectures of the student's grade, in course order.
  final List<LectureWatchEntry> entries;

  /// Every assessment the student handed in, newest first.
  final List<GradingSubmission> submissions;

  final XpSummary xp;

  static List<LectureWatchEntry> _entriesFor(
    ParentReportStudent student,
    List<Lecture> lectures,
    List<LectureWatchRecord> watchRecords,
  ) {
    final byLecture = <String, LectureWatchRecord>{};
    for (final record in watchRecords) {
      final existing = byLecture[record.lectureId];
      // Keep the furthest watch when a lecture somehow has two records.
      if (existing == null ||
          record.watchedPercent > existing.watchedPercent) {
        byLecture[record.lectureId] = record;
      }
    }
    final mine = lectures
        .where((lecture) => lecture.grade == student.grade)
        .toList()
      ..sort((left, right) {
        final sequence = left.sequence.compareTo(right.sequence);
        if (sequence != 0) return sequence;
        final title = left.title.compareTo(right.title);
        if (title != 0) return title;
        return left.id.compareTo(right.id);
      });
    return [
      for (final lecture in mine)
        LectureWatchEntry(lecture: lecture, record: byLecture[lecture.id]),
    ];
  }

  static List<GradingSubmission> _sortedSubmissions(
    List<GradingSubmission> submissions,
  ) {
    final sorted = [...submissions]
      ..sort((left, right) {
        final leftDate = left.submittedAt;
        final rightDate = right.submittedAt;
        if (leftDate == null && rightDate == null) return 0;
        if (leftDate == null) return 1;
        if (rightDate == null) return -1;
        return rightDate.compareTo(leftDate);
      });
    return List.unmodifiable(sorted);
  }

  int get totalLectures => entries.length;

  /// Lectures the student started watching.
  int get attendedCount => entries.where((entry) => entry.attended).length;

  /// Lectures the student finished (80% or more, the app's own line).
  int get completedCount => entries.where((entry) => entry.completed).length;

  /// Mean watched fraction across every lecture of the grade, 0 when the
  /// grade has no lectures yet.
  double get averageWatchFraction {
    if (entries.isEmpty) return 0;
    final total = entries.fold<double>(
      0,
      (sum, entry) => sum + entry.watchedFraction,
    );
    return total / entries.length;
  }

  int get averageWatchPercentLabel => (averageWatchFraction * 100).round();

  /// Practice quizzes: training the student can retake, shown to the teacher
  /// as activity and scores, and kept out of the parent message exactly as
  /// the existing parent report keeps them out.
  List<GradingSubmission> get quizResults =>
      submissions.where((result) => result.type == QuizType.quiz).toList();

  /// Exams (الشوامل): the assessments that count as results.
  List<GradingSubmission> get examResults =>
      submissions.where((result) => result.type == QuizType.exam).toList();

  List<GradingSubmission> get homeworkResults => submissions
      .where((result) => result.type == QuizType.homework)
      .toList();

  /// Exams and homework together: what a parent is told about.
  List<GradingSubmission> get countedResults =>
      submissions.where((result) => !result.isPractice).toList();

  /// Mean score fraction over graded exams and homework, or null when none
  /// of them is graded yet.
  double? get countedAverageFraction {
    final graded = countedResults
        .where((result) => result.isGraded && result.totalScore > 0)
        .toList();
    if (graded.isEmpty) return null;
    var total = 0.0;
    for (final result in graded) {
      final ratio = (result.score ?? 0) / result.totalScore;
      total += ratio < 0 ? 0 : (ratio > 1 ? 1 : ratio);
    }
    return total / graded.length;
  }

  int get pendingGradingCount =>
      countedResults.where((result) => !result.isGraded).length;

  /// The newest sign of activity the stored data carries: a watch save, a
  /// hand-in, or a grading. Null when the student has done nothing yet.
  DateTime? get lastActivityAt {
    DateTime? latest;
    void consider(DateTime? moment) {
      if (moment == null) return;
      if (latest == null || moment.isAfter(latest!)) latest = moment;
    }

    for (final entry in entries) {
      consider(entry.lastWatchedAt);
    }
    for (final result in submissions) {
      consider(result.submittedAt);
      consider(result.gradedAt);
    }
    return latest;
  }
}

/// The parent message built from a student profile: attendance, watch
/// progress, counted grades and activity, ready for the teacher to review in
/// WhatsApp and send themselves. Nothing is sent from inside the app.
class StudentProfileParentReport {
  const StudentProfileParentReport({required this.profile, this.teacherName});

  final StudentProfile profile;
  final String? teacherName;

  static const maxListedResults = 10;

  String get text {
    final student = profile.student;
    final lines = <String>[
      'السلام عليكم،',
      'تقرير متابعة الطالب: ${student.name}',
      'الصف ${student.grade}',
      '',
      'حضر ${profile.attendedCount} من ${profile.totalLectures} محاضرة، '
          'وأكمل ${profile.completedCount} منها.',
      'متوسط نسبة مشاهدة المحاضرات: ${profile.averageWatchPercentLabel}٪',
    ];

    final results = profile.countedResults;
    if (results.isEmpty) {
      lines.add('لا توجد نتائج امتحانات أو واجبات مسجّلة حتى الآن.');
    } else {
      lines.add('');
      lines.add('الدرجات:');
      for (final result in results.take(maxListedResults)) {
        lines.add(
          '${result.quizTitle} (${result.type.label}): '
          '${result.isGraded ? '${result.score} من ${result.totalScore}' : 'قيد التصحيح'}',
        );
      }
      final hidden = results.length - maxListedResults;
      if (hidden > 0) {
        lines.add('وهناك ${assessmentCountLabel(hidden, other: true)} في التطبيق.');
      }
      final graded = results.where((result) => result.isGraded).toList();
      if (graded.isNotEmpty) {
        final earned = graded.fold<int>(0, (sum, r) => sum + (r.score ?? 0));
        final total = graded.fold<int>(0, (sum, r) => sum + r.totalScore);
        lines.add('المجموع في الاختبارات المصححة: $earned من $total');
      }
      if (profile.pendingGradingCount > 0) {
        lines.add(
          'ما زال هناك ${assessmentCountLabel(profile.pendingGradingCount)} قيد التصحيح.',
        );
      }
    }

    lines.add('');
    lines.add(
      'نقاط الخبرة: ${xpPointsLabel(profile.xp.total)} '
      '(المستوى ${profile.xp.level})',
    );
    final lastActivity = profile.lastActivityAt;
    if (lastActivity != null) {
      lines.add('آخر نشاط مسجّل: ${formatDateAr(lastActivity)}');
    }
    lines.add('');
    lines.add('شكرًا لتعاونكم.');
    final signature = teacherName?.trim() ?? '';
    if (signature.isNotEmpty) lines.add(signature);
    return lines.join('\n');
  }

  /// The wa.me link that opens the parent's chat with [text] ready to send.
  Uri whatsappUri(String number) =>
      Uri.parse('https://wa.me/$number?text=${Uri.encodeComponent(text)}');
}
