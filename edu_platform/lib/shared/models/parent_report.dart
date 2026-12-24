import 'grading_submission.dart';
import 'lecture_quiz.dart';
import '../utils/parent_phone.dart';

/// One student as the parent-report screen needs them: who they are and the
/// number the report goes to.
class ParentReportStudent {
  const ParentReportStudent({
    required this.id,
    required this.name,
    required this.grade,
    required this.parentPhone,
    this.deviceId = '',
    this.status = 'active',
    this.joinedAt,
  });

  final String id;
  final String name;
  final int grade;

  /// The phone exactly as it is stored on the student document.
  final String parentPhone;

  /// The phone this student's code is bound to, or empty when the code has not
  /// been used on a phone yet (or a teacher has just cleared it).
  final String deviceId;

  /// `active` or `archived` on the student document. Older records may carry
  /// no status at all; those are read as active, the way they always were.
  final String status;

  /// When the student account was created (`createdAt` on the student
  /// document, read from the same document — no extra read). Null on
  /// older records that carry no stamp. Tracking uses it so a student who
  /// joined after an assessment or lecture already existed is not counted
  /// as missing or absent for it.
  final DateTime? joinedAt;

  /// Whether the teacher archived this student off their list. The record,
  /// its work, plan and code all stay; only the listing changes.
  bool get isArchived => status == 'archived';

  /// Whether the code is currently tied to a phone.
  bool get deviceBound => deviceId.trim().isNotEmpty;

  /// The digits for WhatsApp, or null when the stored number is missing or not
  /// one we can message.
  String? get whatsappNumber => normalizeParentPhone(parentPhone);
}

/// The message a teacher sends a parent on WhatsApp: the student's assessments
/// and what each one scored.
///
/// The text is written to read correctly in a right-to-left chat, so scores are
/// "4 من 7" rather than "4 / 7": digits and a slash carry no direction of their
/// own, and WhatsApp would draw the slash the wrong way round.
class ParentReport {
  const ParentReport({
    required this.studentName,
    required this.grade,
    required this.results,
    this.teacherName,
  });

  final String studentName;
  final int grade;

  /// The teacher's own name, from their user profile. It signs the message, so
  /// a parent sees who is writing; when the profile has no name the message
  /// closes with the thank-you line alone instead of a dangling signature.
  final String? teacherName;

  /// The student's assessments, newest first.
  final List<GradingSubmission> results;

  static const maxListedResults = 10;

  String get text {
    // Practice is training the student can retake as often as they like, so it
    // never reaches a parent as a result and never enters the total.
    final results = this.results.where((result) => !result.isPractice).toList();
    final lines = <String>[
      'السلام عليكم،',
      'تقرير درجات الطالب: $studentName',
      'الصف $grade',
      '',
    ];

    if (results.isEmpty) {
      lines.add('لا توجد نتائج مسجّلة حتى الآن.');
    } else {
      final listed = results.take(maxListedResults);
      for (final result in listed) {
        lines.add(
          '${result.quizTitle} (${result.type.label}): '
          '${result.isGraded ? '${result.score} من ${result.totalScore}' : 'قيد التصحيح'}',
        );
      }
      final hidden = results.length - maxListedResults;
      if (hidden > 0) {
        lines.add(
          'وهناك ${assessmentCountLabel(hidden, other: true)} في التطبيق.',
        );
      }

      final graded = results.where((result) => result.isGraded).toList();
      if (graded.isNotEmpty) {
        final earned = graded.fold<int>(0, (sum, r) => sum + (r.score ?? 0));
        final total = graded.fold<int>(0, (sum, r) => sum + r.totalScore);
        lines.add('');
        lines.add('المجموع في الاختبارات المصححة: $earned من $total');
      }
      final pending = results.length - graded.length;
      if (pending > 0) {
        lines.add('ما زال هناك ${assessmentCountLabel(pending)} قيد التصحيح.');
      }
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

/// "اختبار واحد", "اختباران", "3 اختبارات", "11 اختبارًا", and the "آخر" forms
/// used when counting what is left beyond the listed ones.
String assessmentCountLabel(int count, {bool other = false}) {
  if (count == 1) return other ? 'اختبار واحد آخر' : 'اختبار واحد';
  if (count == 2) return other ? 'اختباران آخران' : 'اختباران';
  if (count <= 10) return other ? '$count اختبارات أخرى' : '$count اختبارات';
  return other ? '$count اختبارًا آخر' : '$count اختبارًا';
}
