import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/error/failures.dart';
import '../../../../shared/models/parent_report.dart';
import '../../domain/repositories/parent_reports_repository.dart';

/// The teacher's students, straight from the students collection.
///
/// The query filters on `teacherId` alone, which the rules already allow and
/// which needs no composite index; inactive students are dropped after the read
/// so the index stays a single field.
class FirestoreParentReportsRepository implements ParentReportsRepository {
  FirestoreParentReportsRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  Future<ParentReportStudentPage> getTeacherStudents({
    int pageSize = ParentReportsRepository.pageSize,
    String? cursor,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');

    try {
      final roleData = (await _firestore
              .collection('users')
              .doc(user.uid)
              .get())
          .data();
      if (roleData?['role'] != 'teacher') {
        throw const AppFailure('تقارير أولياء الأمور متاحة للمدرس فقط.');
      }

      // Pages follow the document id, the one order every query has without an
      // index, and the page is sorted by name for the reader. One extra row is
      // read to know whether another page exists.
      final Query<Map<String, dynamic>> ordered = _firestore
          .collection('students')
          .where('teacherId', isEqualTo: user.uid)
          .orderBy('__name__');
      final query = cursor == null || cursor.isEmpty
          ? ordered.limit(pageSize + 1)
          : ordered.startAfter([cursor]).limit(pageSize + 1);
      final snapshot = await query.get();
      final documents = snapshot.docs.take(pageSize).toList();
      final hasMore = snapshot.docs.length > pageSize;

      final students = <ParentReportStudent>[];
      for (final document in documents) {
        final data = document.data();
        final status = data['status'];
        if (status is String && status.isNotEmpty && status != 'active') {
          continue;
        }
        students.add(
          ParentReportStudent(
            id: document.id,
            name: (data['name'] as String?)?.trim().isNotEmpty == true
                ? (data['name'] as String).trim()
                : 'طالب',
            grade: (data['grade'] as num?)?.toInt() ?? 0,
            parentPhone: (data['parentPhone'] as String?)?.trim() ?? '',
            deviceId: (data['deviceId'] as String?)?.trim() ?? '',
          ),
        );
      }
      students.sort((left, right) => left.name.compareTo(right.name));
      return ParentReportStudentPage(
        students: students,
        hasMore: hasMore,
        cursor: documents.isEmpty ? cursor : documents.last.id,
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل الطلاب.');
    }
  }
}
