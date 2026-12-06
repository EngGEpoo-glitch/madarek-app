import 'package:cloud_firestore/cloud_firestore.dart';

/// A question a student sent from a lecture with "اسأل المدرس".
///
/// It is written to the `questions` collection and answered by the teacher; the
/// rules let only that lecture's teacher read and answer it.
class StudentQuestion {
  const StudentQuestion({
    required this.id,
    required this.lectureId,
    required this.studentId,
    required this.message,
    required this.status,
    this.answer,
    this.createdAt,
  });

  final String id;
  final String lectureId;
  final String studentId;
  final String message;
  final String status;
  final String? answer;
  final DateTime? createdAt;

  bool get isOpen => status == 'open';

  /// Returns null for a document missing what the screen needs, so one broken
  /// record never empties the teacher's list.
  static StudentQuestion? tryParse(String id, Map<String, dynamic> data) {
    final lectureId = data['lectureId'];
    final studentId = data['studentId'];
    final message = data['message'];
    if (lectureId is! String || studentId is! String || message is! String) {
      return null;
    }
    final createdAt = data['createdAt'];
    final answer = data['answer'];
    return StudentQuestion(
      id: id,
      lectureId: lectureId,
      studentId: studentId,
      message: message,
      status: data['status'] is String ? data['status'] as String : 'open',
      answer: answer is String && answer.trim().isNotEmpty ? answer : null,
      createdAt: createdAt is Timestamp ? createdAt.toDate() : null,
    );
  }
}
