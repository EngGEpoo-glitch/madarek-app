import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/error/failures.dart';
import '../../domain/models/support_report.dart';
import '../../domain/repositories/support_repository.dart';

/// Support reports against Firestore.
///
/// The student a report is about is never taken from the caller: it comes from
/// the caller's own `users` document, so a signed-in account can only file a
/// report about itself, which is what the rules also require.
class FirestoreSupportRepository implements SupportRepository {
  FirestoreSupportRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  Future<void> fileReport({
    required String summary,
    required List<SupportMessage> transcript,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');

    try {
      final profile =
          (await _firestore.collection('users').doc(user.uid).get()).data() ??
          const <String, dynamic>{};
      final role = profile['role'] as String?;
      final name = profile['name'] as String? ?? '';

      String? studentId;
      String studentName = '';
      String? teacherId;
      if (role == 'student') {
        final id = profile['studentId'];
        if (id is String && id.isNotEmpty) {
          final student =
              (await _firestore.collection('students').doc(id).get()).data() ??
              const <String, dynamic>{};
          studentId = id;
          studentName = student['name'] as String? ?? name;
          teacherId = student['teacherId'] as String?;
        }
      }

      await _firestore.collection('supportReports').add({
        'summary': summary,
        'transcript': transcript.map((message) => message.toJson()).toList(),
        'status': 'new',
        'studentId': studentId,
        'studentName': studentName,
        'teacherId': teacherId,
        'raisedByUid': user.uid,
        'raisedByName': name,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر إرسال البلاغ للفريق.');
    }
  }

  @override
  Future<List<SupportReport>> getReports() async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');

    try {
      final profile =
          (await _firestore.collection('users').doc(user.uid).get()).data() ??
          const <String, dynamic>{};
      final role = profile['role'] as String?;

      Query<Map<String, dynamic>> query = _firestore.collection(
        'supportReports',
      );
      if (role == 'admin') {
        // The administrator sees the whole queue.
      } else if (role == 'teacher') {
        query = query.where('teacherId', isEqualTo: user.uid);
      } else {
        query = query.where('raisedByUid', isEqualTo: user.uid);
      }

      final snapshot = await query.get();
      final reports = snapshot.docs
          .map((doc) => SupportReport.fromJson(doc.id, doc.data()))
          .toList();
      reports.sort((left, right) {
        final a = left.createdAt;
        final b = right.createdAt;
        if (a == null && b == null) return 0;
        if (a == null) return 1;
        if (b == null) return -1;
        return b.compareTo(a);
      });
      return reports;
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل البلاغات.');
    }
  }

  @override
  Future<void> setStatus(String reportId, SupportStatus status) async {
    try {
      await _firestore.collection('supportReports').doc(reportId).update({
        'status': switch (status) {
          SupportStatus.newReport => 'new',
          SupportStatus.open => 'open',
          SupportStatus.closed => 'closed',
        },
      });
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحديث حالة البلاغ.');
    }
  }
}
