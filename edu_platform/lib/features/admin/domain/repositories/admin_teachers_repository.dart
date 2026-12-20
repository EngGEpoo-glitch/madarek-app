import '../models/admin_teacher_students.dart';
import '../student_export.dart';

/// The admin's «المدرسين» expansion: teachers with their students, monthly
/// renewal, adding a code into a teacher's package, and student export.
///
/// Kept as its own repository beside the existing admin repository so this
/// lands in new files only and never rewrites the existing admin screens'
/// data path. Every read/write here is admin-only in the Firestore rules:
/// a teacher can read only their own students, a student only themselves,
/// and nobody but the admin can move a student's end date without a code.
abstract interface class AdminTeachersRepository {
  /// Every teacher with their student count and default package.
  Future<List<AdminTeacherSummary>> getTeachers();

  /// One teacher's students, name-sorted, without any quiz/grade data.
  Future<List<AdminStudentRow>> getStudents(String teacherId);

  /// Every student on the platform with their teacher's name, for export.
  Future<List<ExportStudent>> getAllStudentsForExport();

  /// One teacher's students with the teacher's name, for export.
  Future<List<ExportStudent>> getTeacherStudentsForExport(String teacherId);

  /// Renews one student by one month. Only the end date moves: the
  /// student's identity, sign-in, code, and device binding are untouched,
  /// so they are never logged out and never need a new code or new data.
  Future<RenewalOutcome> renewStudent(String studentId, {DateTime? now});

  /// Renews every renewable student of [teacherId] by one month, in one
  /// action, with the same identity guarantee as [renewStudent].
  Future<RenewalOutcome> renewAllStudents(String teacherId, {DateTime? now});

  /// Adds one new code for [teacherId]. The code enters the teacher's
  /// package automatically: pass [packageId] the first time (or to change
  /// it) and it becomes the teacher's package for every later code, which
  /// then needs no package choice at all.
  Future<AddedTeacherCode> addCodeForTeacher(
    String teacherId, {
    String? packageId,
  });
}
