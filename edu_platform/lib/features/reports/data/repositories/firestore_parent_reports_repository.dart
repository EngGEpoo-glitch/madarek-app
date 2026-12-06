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
  Future<List<ParentReportStudent>> getTeacherStudents() async {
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

      final snapshot = await _firestore
          .collection('students')
          .where('teacherId', isEqualTo: user.uid)
          .get();

      final students = <ParentReportStudent>[];
      for (final document in snapshot.docs) {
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
          ),
        );
      }
      students.sort((left, right) => left.name.compareTo(right.name));
      return students;
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل الطلاب.');
    }
  }
}
