import 'package:cloud_firestore/cloud_firestore.dart';

/// One message in a support conversation, as it is stored with a report.
class SupportMessage {
  const SupportMessage({required this.fromUser, required this.text});

  final bool fromUser;
  final String text;

  Map<String, dynamic> toJson() => {'fromUser': fromUser, 'text': text};

  factory SupportMessage.fromJson(Map<String, dynamic> json) => SupportMessage(
    fromUser: json['fromUser'] == true,
    text: json['text'] as String? ?? '',
  );
}

enum SupportStatus { newReport, open, closed }

SupportStatus supportStatusFromString(String? value) => switch (value) {
  'open' => SupportStatus.open,
  'closed' => SupportStatus.closed,
  _ => SupportStatus.newReport,
};

String supportStatusLabel(SupportStatus status) => switch (status) {
  SupportStatus.newReport => 'جديد',
  SupportStatus.open => 'قيد المعالجة',
  SupportStatus.closed => 'تم',
};

/// A problem a user reported from the support chat, for the team to act on.
///
/// The chat itself cannot fix a student's problem, so when the conversation
/// reaches something only a person can settle, it files one of these instead
/// of pretending to solve it.
class SupportReport {
  const SupportReport({
    required this.id,
    required this.summary,
    required this.transcript,
    required this.status,
    this.studentId,
    this.studentName = '',
    this.teacherId,
    this.raisedByUid = '',
    this.raisedByName = '',
    this.createdAt,
  });

  factory SupportReport.fromJson(String id, Map<String, dynamic> json) {
    final messages = json['transcript'];
    final createdAt = json['createdAt'];
    return SupportReport(
      id: id,
      summary: json['summary'] as String? ?? '',
      transcript: messages is List
          ? messages
                .whereType<Map>()
                .map((m) => SupportMessage.fromJson(Map<String, dynamic>.from(m)))
                .toList(growable: false)
          : const [],
      status: supportStatusFromString(json['status'] as String?),
      studentId: json['studentId'] as String?,
      studentName: json['studentName'] as String? ?? '',
      teacherId: json['teacherId'] as String?,
      raisedByUid: json['raisedByUid'] as String? ?? '',
      raisedByName: json['raisedByName'] as String? ?? '',
      createdAt: createdAt is Timestamp ? createdAt.toDate() : null,
    );
  }

  final String id;
  final String summary;
  final List<SupportMessage> transcript;
  final SupportStatus status;
  final String? studentId;
  final String studentName;
  final String? teacherId;
  final String raisedByUid;
  final String raisedByName;
  final DateTime? createdAt;

  bool get concernsStudent => (studentId ?? '').isNotEmpty;

  /// The line the team reads first: who it is about, or that it is not about
  /// a particular student.
  String get subjectLine => concernsStudent
      ? (studentName.isEmpty ? 'طالب' : studentName)
      : 'مشكلة عامة في التطبيق';
}
