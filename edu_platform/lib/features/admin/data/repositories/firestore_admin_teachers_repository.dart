import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/error/failures.dart';
import '../../domain/models/admin_teacher_students.dart';
import '../../domain/renewal_month.dart';
import '../../domain/repositories/admin_repository.dart';
import '../../domain/repositories/admin_teachers_repository.dart';
import '../../domain/student_export.dart';

/// Firestore implementation of the admin «المدرسين» expansion.
///
/// Nothing here needs a rules change: the rules already let the admin read
/// every teacher/student/package, update a student, write a teacher, and
/// create a code stamped with its teacher and package — and already refuse
/// all of that to teachers (beyond their own students), students, and
/// signed-out callers. `test_rules/admin_teachers_export.test.mjs` pins
/// that boundary so the export can never quietly widen.
class FirestoreAdminTeachersRepository implements AdminTeachersRepository {
  FirestoreAdminTeachersRepository({
    required this._firestore,
    required this._adminRepository,
  });

  final FirebaseFirestore _firestore;

  /// Code generation stays the existing admin repository's job, so a code
  /// added here is byte-for-byte the code the توليد الأكواد tab makes:
  /// teacher, package, allowed grades, duration, seven-day activation.
  final AdminRepository _adminRepository;

  /// Firestore batches cap at 500 writes; renew in smaller chunks so one
  /// teacher with hundreds of students still renews in a few commits.
  static const _batchChunk = 400;

  @override
  Future<List<AdminTeacherSummary>> getTeachers() async {
    try {
      final snapshot = await _firestore.collection('teachers').get();
      final teachers = snapshot.docs
          .map((document) {
            final data = document.data();
            return AdminTeacherSummary(
              id: document.id,
              name: data['name'] as String? ?? '',
              email: data['email'] as String? ?? '',
              phone: data['phone'] as String? ?? '',
              subject: data['subject'] as String? ?? '',
              isActive: data['status'] == 'active',
              studentCount: 0,
              defaultPackageId: data['defaultPackageId'] as String?,
            );
          })
          .toList(growable: false);
      final counts = await Future.wait(
        teachers.map((teacher) => _studentCount(teacher.id)),
      );
      final result = [
        for (final (index, teacher) in teachers.indexed)
          AdminTeacherSummary(
            id: teacher.id,
            name: teacher.name,
            email: teacher.email,
            phone: teacher.phone,
            subject: teacher.subject,
            isActive: teacher.isActive,
            studentCount: counts[index],
            defaultPackageId: teacher.defaultPackageId,
          ),
      ]..sort((a, b) => a.name.compareTo(b.name));
      return result;
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل قائمة المدرسين.');
    }
  }

  Future<int> _studentCount(String teacherId) async {
    try {
      final result = await _firestore
          .collection('students')
          .where('teacherId', isEqualTo: teacherId)
          .count()
          .get();
      return result.count ?? 0;
    } on FirebaseException {
      return 0;
    }
  }

  AdminStudentRow _row(QueryDocumentSnapshot<Map<String, dynamic>> document) {
    final data = document.data();
    // Only identity/contact/end-date fields are read. totalScore, the
    // activation code, and device binding never enter this view or an
    // export built from it.
    return AdminStudentRow(
      id: document.id,
      name: data['name'] as String? ?? '',
      teacherId: data['teacherId'] as String? ?? '',
      grade: (data['grade'] as num?)?.toInt() ?? 0,
      parentPhone: data['parentPhone'] as String? ?? '',
      recoveryEmail: data['recoveryEmail'] as String? ?? '',
      status: data['status'] as String? ?? '',
      subscriptionEndsAt: (data['subscriptionEndsAt'] as Timestamp?)?.toDate(),
    );
  }

  @override
  Future<List<AdminStudentRow>> getStudents(String teacherId) async {
    try {
      final snapshot = await _firestore
          .collection('students')
          .where('teacherId', isEqualTo: teacherId)
          .get();
      return snapshot.docs.map(_row).toList()
        ..sort((a, b) => a.name.compareTo(b.name));
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل طلاب المدرس.');
    }
  }

  @override
  Future<List<ExportStudent>> getTeacherStudentsForExport(
    String teacherId,
  ) async {
    final teacherName = await _teacherName(teacherId);
    final students = await getStudents(teacherId);
    return [
      for (final student in students)
        ExportStudent(row: student, teacherName: teacherName),
    ];
  }

  @override
  Future<List<ExportStudent>> getAllStudentsForExport() async {
    try {
      final results = await Future.wait([
        _firestore.collection('teachers').get(),
        _firestore.collection('students').get(),
      ]);
      final teacherNames = {
        for (final document in results[0].docs)
          document.id: document.data()['name'] as String? ?? '',
      };
      final students = results[1].docs.map(_row).toList()
        ..sort((a, b) {
          final byTeacher = (teacherNames[a.teacherId] ?? '').compareTo(
            teacherNames[b.teacherId] ?? '',
          );
          return byTeacher != 0 ? byTeacher : a.name.compareTo(b.name);
        });
      return [
        for (final student in students)
          ExportStudent(
            row: student,
            teacherName: teacherNames[student.teacherId] ?? '',
          ),
      ];
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تجهيز تصدير الطلاب.');
    }
  }

  Future<String> _teacherName(String teacherId) async {
    try {
      final document = await _firestore
          .collection('teachers')
          .doc(teacherId)
          .get();
      return document.data()?['name'] as String? ?? '';
    } on FirebaseException {
      return '';
    }
  }

  @override
  Future<RenewalOutcome> renewStudent(String studentId, {DateTime? now}) async {
    try {
      final reference = _firestore.collection('students').doc(studentId);
      final document = await reference.get();
      if (!document.exists) {
        throw const AppFailure('الطالب غير موجود.');
      }
      final data = document.data()!;
      final row = AdminStudentRow(
        id: document.id,
        name: data['name'] as String? ?? '',
        teacherId: data['teacherId'] as String? ?? '',
        grade: (data['grade'] as num?)?.toInt() ?? 0,
        parentPhone: data['parentPhone'] as String? ?? '',
        status: data['status'] as String? ?? '',
        subscriptionEndsAt: (data['subscriptionEndsAt'] as Timestamp?)
            ?.toDate(),
      );
      final plan = planRenewal([row], now ?? DateTime.now());
      await _applyRenewal(plan);
      return plan.outcome;
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تجديد اشتراك الطالب.');
    }
  }

  @override
  Future<RenewalOutcome> renewAllStudents(
    String teacherId, {
    DateTime? now,
  }) async {
    final students = await getStudents(teacherId);
    final plan = planRenewal(students, now ?? DateTime.now());
    try {
      await _applyRenewal(plan);
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تجديد طلاب المدرس.');
    }
    return plan.outcome;
  }

  /// Writes exactly one field per student: the new end date. Identity,
  /// sign-in email/uid, activation code, and device binding are never in
  /// the update, so no student is logged out or asked for a new code or
  /// new data by a renewal.
  Future<void> _applyRenewal(RenewalPlan plan) async {
    for (var start = 0; start < plan.moves.length; start += _batchChunk) {
      final chunk = plan.moves.skip(start).take(_batchChunk);
      final batch = _firestore.batch();
      for (final move in chunk) {
        batch.update(_firestore.collection('students').doc(move.studentId), {
          'subscriptionEndsAt': Timestamp.fromDate(move.to),
        });
      }
      await batch.commit();
    }
  }

  @override
  Future<AddedTeacherCode> addCodeForTeacher(
    String teacherId, {
    String? packageId,
  }) async {
    try {
      final teacherRef = _firestore.collection('teachers').doc(teacherId);
      final teacher = await teacherRef.get();
      if (!teacher.exists) {
        throw const AppFailure('المدرس غير موجود.');
      }
      // The code enters the teacher's package automatically. The admin
      // picks the package once; from then on it is remembered on the
      // teacher and every later code joins it with no choice needed.
      final effectivePackageId =
          packageId ?? teacher.data()?['defaultPackageId'] as String?;
      if (effectivePackageId == null || effectivePackageId.isEmpty) {
        throw const AppFailure(
          'اختر باقة المدرس أول مرة، وبعدها كل كود جديد هيدخلها تلقائيًا.',
        );
      }
      final package = await _firestore
          .collection('packages')
          .doc(effectivePackageId)
          .get();
      if (!package.exists) {
        throw const AppFailure('باقة المدرس غير موجودة؛ اختر باقة صالحة.');
      }
      final codes = await _adminRepository.generateCodes(
        teacherId: teacherId,
        packageId: effectivePackageId,
        count: 1,
      );
      if (packageId != null &&
          packageId != teacher.data()?['defaultPackageId']) {
        await teacherRef.update({'defaultPackageId': packageId});
      }
      return AddedTeacherCode(
        code: codes.single,
        teacherId: teacherId,
        packageId: effectivePackageId,
        packageName: package.data()?['name'] as String? ?? '',
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر إضافة كود للمدرس.');
    }
  }
}
