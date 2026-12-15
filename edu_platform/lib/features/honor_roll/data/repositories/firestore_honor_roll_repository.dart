import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/error/failures.dart';
import '../../domain/award_batches.dart';
import '../../domain/models/honor_roll.dart';
import '../../domain/repositories/honor_roll_repository.dart';

/// The teacher's monthly top five, summed from the XP award documents.
///
/// One query loads the teacher's students, then one query per student loads the
/// awards that fall inside the month. Both are single-field queries, so they use
/// the automatic indexes and need nothing in firestore.indexes.json, and the
/// rules already let a teacher read their own students' awards.
///
/// Nothing is written: the list is derived from the same immutable awards the
/// student screens sum, so the month's standings cannot drift from a student's
/// own XP total.
class FirestoreHonorRollRepository implements HonorRollRepository {
  FirestoreHonorRollRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  /// The most students one honour-roll load will consider.
  static const studentCap = 500;

  /// How many per-student award queries run at the same time.
  static const awardBatchSize = 20;

  @override
  Future<HonorRoll> getMonthlyHonorRoll({
    required HonorRollMonth month,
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
        throw const AppFailure('لوحة الشرف متاحة للمدرس فقط.');
      }

      // A class is tens of students; a school-sized teacher is hundreds. The
      // cap is a backstop so one account cannot ask the client for thousands of
      // documents in one read, and the id order keeps it stable between loads.
      final snapshot = await _firestore
          .collection('students')
          .where('teacherId', isEqualTo: user.uid)
          .orderBy(FieldPath.documentId)
          .limit(studentCap)
          .get();

      final students = <({String id, String name})>[];
      for (final document in snapshot.docs) {
        final data = document.data();
        final status = data['status'];
        if (status is String && status.isNotEmpty && status != 'active') {
          continue;
        }
        final name = (data['name'] as String?)?.trim() ?? '';
        students.add((id: document.id, name: name.isEmpty ? 'طالب' : name));
      }

      // One query per student: the awards are a subcollection, and the month
      // filter is a range on a single field, so no index is needed. They run in
      // batches of [awardBatchSize] instead of all at once, so a teacher with
      // hundreds of students does not open hundreds of requests in one burst.
      //
      // The real fix is one query instead of N: an `xpAwards` collection-group
      // query needs a teacherId on each award, which means changing the write
      // path and backfilling the awards that already exist.
      final entries = await inBatches(
        students,
        awardBatchSize,
        (student) => _pointsInMonth(
          studentId: student.id,
          name: student.name,
          month: month,
        ),
      );

      return HonorRoll.build(
        month: month,
        entries: entries,
        classSize: students.length,
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل لوحة الشرف.');
    }
  }

  Future<HonorRollEntry> _pointsInMonth({
    required String studentId,
    required String name,
    required HonorRollMonth month,
  }) async {
    final snapshot = await _firestore
        .collection('students')
        .doc(studentId)
        .collection('xpAwards')
        .where(
          'awardedAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(month.startUtc),
        )
        .where('awardedAt', isLessThan: Timestamp.fromDate(month.endUtc))
        .get();
    var points = 0;
    for (final document in snapshot.docs) {
      points += (document.data()['points'] as num?)?.toInt() ?? 0;
    }
    return HonorRollEntry(studentId: studentId, name: name, points: points);
  }
}
