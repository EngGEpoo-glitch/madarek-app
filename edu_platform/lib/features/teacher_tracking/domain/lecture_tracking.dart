import '../../../shared/models/grading_submission.dart';
import '../../../shared/models/lecture_quiz.dart';
import '../../../shared/models/parent_report.dart';
import '../../attendance/domain/attendance.dart';

/// Teacher tracking for one lecture: who handed in each كويز/واجب/امتحان,
/// who has not yet, who closed the full mark (قفّل الدرجة), and who
/// recorded attendance. Pure logic over documents the app already stores;
/// the repository reads one lecture's quizzes and submissions in two
/// queries and every tab, filter and search after that is local.
///
/// Privacy is structural: a row carries the student's name and grade only.
/// No student phone, no email, no parent phone ever enters this model.
class LectureAssessment {
  const LectureAssessment({
    required this.quizId,
    required this.lectureId,
    required this.title,
    required this.type,
    required this.totalScore,
    this.createdAt,
  });

  final String quizId;
  final String lectureId;
  final String title;
  final QuizType type;
  final int totalScore;

  /// When the teacher created the assessment, when the document carries
  /// it. A student who joined after this moment is not counted missing.
  final DateTime? createdAt;
}

/// Everything tracking needs for one lecture, from two queries.
class LectureTrackingData {
  const LectureTrackingData({
    required this.assessments,
    required this.submissions,
  });

  final List<LectureAssessment> assessments;

  /// Hand-ins for this lecture only, any type. Practice quizzes may hold
  /// several attempts per student; the best one is the row's result.
  final List<GradingSubmission> submissions;

  LectureAssessment? assessmentOfType(QuizType type) {
    for (final assessment in assessments) {
      if (assessment.type == type) return assessment;
    }
    return null;
  }
}

enum TrackingState {
  /// Handed in and graded below the full mark.
  submitted,

  /// Handed in, waiting for the teacher's mark.
  ungraded,

  /// Handed in with the full mark — قفّل الدرجة.
  fullMarks,

  /// Nothing handed in yet.
  missing,

  /// Joined after the assessment already existed and has not handed in:
  /// shown honestly, never counted as missing or absent.
  joinedLate,
}

class StudentTrackingRow {
  const StudentTrackingRow({
    required this.student,
    required this.state,
    this.submission,
  });

  final ParentReportStudent student;
  final TrackingState state;

  /// The student's best hand-in for the assessment, when there is one.
  final GradingSubmission? submission;

  bool get isFullMarks => state == TrackingState.fullMarks;
  bool get isMissing => state == TrackingState.missing;
  bool get hasSubmitted => submission != null;
}

/// One assessment tab of one lecture: the rows plus the headline numbers
/// (سلّم / لسه / قفّل). [assessment] is null when the lecture has no
/// assessment of this type — the «مفيش امتحان» state, not an error.
class AssessmentTracking {
  const AssessmentTracking({required this.assessment, required this.rows});

  final LectureAssessment? assessment;
  final List<StudentTrackingRow> rows;

  bool get hasAssessment => assessment != null;
  int get submittedCount => rows.where((row) => row.hasSubmitted).length;
  int get missingCount => rows.where((row) => row.isMissing).length;
  int get fullMarksCount => rows.where((row) => row.isFullMarks).length;
  int get joinedLateCount =>
      rows.where((row) => row.state == TrackingState.joinedLate).length;
}

/// The best hand-in of [studentId] for [quizId]: highest score wins, an
/// ungraded attempt never beats a graded one, ties keep the newest.
GradingSubmission? bestSubmissionFor(
  Iterable<GradingSubmission> submissions,
  String studentId,
  String quizId,
) {
  GradingSubmission? best;
  for (final submission in submissions) {
    if (submission.studentId != studentId || submission.quizId != quizId) {
      continue;
    }
    if (best == null) {
      best = submission;
      continue;
    }
    final score = submission.score ?? -1;
    final bestScore = best.score ?? -1;
    if (score > bestScore) {
      best = submission;
    } else if (score == bestScore) {
      final at = submission.submittedAt;
      final bestAt = best.submittedAt;
      if (at != null && (bestAt == null || at.isAfter(bestAt))) {
        best = submission;
      }
    }
  }
  return best;
}

bool _joinedAfter(ParentReportStudent student, DateTime? moment) {
  final joinedAt = student.joinedAt;
  return joinedAt != null && moment != null && joinedAt.isAfter(moment);
}

/// Builds one assessment tab. Archived students never appear, whatever
/// list the caller hands in; the caller passes the lecture grade's active
/// students. A student who joined after the assessment was created and
/// has not handed in is [TrackingState.joinedLate], outside the missing
/// count. When either date is missing the student counts normally — the
/// data to excuse them simply is not there.
AssessmentTracking trackAssessment({
  required List<ParentReportStudent> students,
  required LectureAssessment? assessment,
  required List<GradingSubmission> submissions,
}) {
  if (assessment == null) {
    return const AssessmentTracking(assessment: null, rows: []);
  }
  final rows = <StudentTrackingRow>[];
  for (final student in students) {
    if (student.isArchived) continue;
    final submission = bestSubmissionFor(
      submissions,
      student.id,
      assessment.quizId,
    );
    final TrackingState state;
    if (submission == null) {
      state = _joinedAfter(student, assessment.createdAt)
          ? TrackingState.joinedLate
          : TrackingState.missing;
    } else if (submission.score == null) {
      state = TrackingState.ungraded;
    } else if (assessment.totalScore > 0 &&
        submission.score! >= assessment.totalScore) {
      state = TrackingState.fullMarks;
    } else {
      state = TrackingState.submitted;
    }
    rows.add(
      StudentTrackingRow(
        student: student,
        state: state,
        submission: submission,
      ),
    );
  }
  return AssessmentTracking(assessment: assessment, rows: rows);
}

/// One student's attendance row for one lecture.
class StudentAttendanceRow {
  const StudentAttendanceRow({
    required this.student,
    required this.record,
    required this.joinedLate,
  });

  final ParentReportStudent student;
  final AttendanceRecord? record;

  /// Joined after the lecture already existed and has no record: not
  /// counted absent.
  final bool joinedLate;

  bool get isPresent => record != null;
  bool get isAbsent => record == null && !joinedLate;
}

class AttendanceTracking {
  const AttendanceTracking({required this.rows});

  final List<StudentAttendanceRow> rows;

  int get presentCount => rows.where((row) => row.isPresent).length;
  int get absentCount => rows.where((row) => row.isAbsent).length;
  int get joinedLateCount => rows.where((row) => row.joinedLate).length;
}

AttendanceTracking trackAttendance({
  required List<ParentReportStudent> students,
  required List<AttendanceRecord> records,
  DateTime? lectureCreatedAt,
}) {
  final byStudent = {for (final record in records) record.studentId: record};
  return AttendanceTracking(
    rows: [
      for (final student in students)
        if (!student.isArchived)
          StudentAttendanceRow(
            student: student,
            record: byStudent[student.id],
            joinedLate:
                byStudent[student.id] == null &&
                _joinedAfter(student, lectureCreatedAt),
          ),
    ],
  );
}

/// The tracking filters of the approved preview.
enum TrackingFilter { all, fullMarks, missing }

extension TrackingFilterLabel on TrackingFilter {
  String get label => switch (this) {
    TrackingFilter.all => 'الكل',
    TrackingFilter.fullMarks => 'قفّل الدرجة',
    TrackingFilter.missing => 'لسه ما سلّمش',
  };
}

bool trackingRowMatches(
  StudentTrackingRow row, {
  required TrackingFilter filter,
  required String query,
}) {
  final matchesFilter = switch (filter) {
    TrackingFilter.all => true,
    TrackingFilter.fullMarks => row.isFullMarks,
    TrackingFilter.missing => row.isMissing,
  };
  if (!matchesFilter) return false;
  final needle = query.trim();
  return needle.isEmpty || row.student.name.contains(needle);
}

bool attendanceRowMatches(
  StudentAttendanceRow row, {
  required TrackingFilter filter,
  required String query,
}) {
  // Attendance has no full mark; its «لسه» filter is the absent list, and
  // the full-marks filter simply matches nobody there.
  final matchesFilter = switch (filter) {
    TrackingFilter.all => true,
    TrackingFilter.fullMarks => false,
    TrackingFilter.missing => row.isAbsent,
  };
  if (!matchesFilter) return false;
  final needle = query.trim();
  return needle.isEmpty || row.student.name.contains(needle);
}
