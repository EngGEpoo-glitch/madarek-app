import 'dart:math';

import '../../../../core/error/failures.dart';
import '../../domain/models/admin_teacher_students.dart';
import '../../domain/models/subscription_package.dart';
import '../../domain/renewal_month.dart';
import '../../domain/repositories/admin_teachers_repository.dart';
import '../../domain/student_export.dart';

/// In-memory stand-in used when Firebase is not configured (previews and
/// tests). All people here are invented; no real student data ever enters
/// a mock, an export test, or a golden.
class MockAdminTeachersRepository implements AdminTeachersRepository {
  MockAdminTeachersRepository({
    List<AdminTeacherSummary>? teachers,
    List<AdminStudentRow>? students,
    List<SubscriptionPackage>? packages,
  }) : _teachers = List.of(teachers ?? _demoTeachers),
       _students = List.of(students ?? _demoStudents),
       _packages = List.of(packages ?? _demoPackages);

  final List<AdminTeacherSummary> _teachers;
  final List<AdminStudentRow> _students;
  final List<SubscriptionPackage> _packages;

  /// Identity fields a real student record also carries. Renewal must
  /// never move any of these; tests read them back through
  /// [debugIdentityOf] to prove a bulk renewal changed nothing but dates.
  final Map<String, Map<String, String>> _identities = {
    for (final student in _demoStudents)
      student.id: {
        'authUid': 'uid-${student.id}',
        'activationCode': 'CODE${student.id}',
        'deviceId': 'device-${student.id}',
        'name': student.name,
      },
  };

  /// Codes this mock created, with the teacher/package they entered.
  final List<AddedTeacherCode> createdCodes = [];

  Map<String, String>? debugIdentityOf(String studentId) =>
      _identities[studentId];

  static const _demoTeachers = [
    AdminTeacherSummary(
      id: 'teacher-001',
      name: 'د. محمد أحمد',
      email: 'mohamed@example.com',
      phone: '01000000001',
      subject: 'رياضيات',
      isActive: true,
      studentCount: 3,
      defaultPackageId: 'package-30',
    ),
    AdminTeacherSummary(
      id: 'teacher-002',
      name: 'أ. منى إبراهيم',
      email: 'mona@example.com',
      phone: '01000000002',
      subject: 'فيزياء',
      isActive: true,
      studentCount: 2,
    ),
  ];

  static final _demoStudents = [
    AdminStudentRow(
      id: 'student-001',
      name: 'أحمد سامي',
      teacherId: 'teacher-001',
      grade: 3,
      parentPhone: '01011111111',
      recoveryEmail: 'ahmed@example.com',
      status: 'active',
      subscriptionEndsAt: DateTime(2027, 1, 15),
    ),
    AdminStudentRow(
      id: 'student-002',
      name: 'سارة خالد',
      teacherId: 'teacher-001',
      grade: 3,
      parentPhone: '01022222222',
      recoveryEmail: 'sara@example.com',
      status: 'active',
      subscriptionEndsAt: DateTime(2026, 12, 1),
    ),
    AdminStudentRow(
      id: 'student-003',
      name: 'عمر وليد',
      teacherId: 'teacher-001',
      grade: 2,
      parentPhone: '01033333333',
      status: 'archived',
      subscriptionEndsAt: DateTime(2027, 2, 1),
    ),
    AdminStudentRow(
      id: 'student-004',
      name: 'نور الدين حسن',
      teacherId: 'teacher-002',
      grade: 2,
      parentPhone: '01044444444',
      recoveryEmail: 'nour@example.com',
      status: 'active',
      subscriptionEndsAt: DateTime(2027, 1, 31),
    ),
    const AdminStudentRow(
      id: 'student-005',
      name: 'ليلى عمرو',
      teacherId: 'teacher-002',
      grade: 1,
      parentPhone: '01055555555',
      status: 'active',
    ),
  ];

  static const _demoPackages = [
    SubscriptionPackage(
      id: 'package-30',
      name: 'باقة شهر',
      codeCount: 100,
      durationDays: 30,
      price: 500,
    ),
    SubscriptionPackage(
      id: 'package-90',
      name: 'باقة ترم',
      codeCount: 300,
      durationDays: 90,
      price: 1200,
    ),
  ];

  @override
  Future<List<AdminTeacherSummary>> getTeachers() async => [
    for (final teacher in _teachers)
      AdminTeacherSummary(
        id: teacher.id,
        name: teacher.name,
        email: teacher.email,
        phone: teacher.phone,
        subject: teacher.subject,
        isActive: teacher.isActive,
        studentCount: _students
            .where((student) => student.teacherId == teacher.id)
            .length,
        defaultPackageId: teacher.defaultPackageId,
      ),
  ];

  @override
  Future<List<AdminStudentRow>> getStudents(String teacherId) async =>
      _students.where((student) => student.teacherId == teacherId).toList()
        ..sort((a, b) => a.name.compareTo(b.name));

  @override
  Future<List<ExportStudent>> getTeacherStudentsForExport(
    String teacherId,
  ) async {
    final teacher = _teachers.where((t) => t.id == teacherId).firstOrNull;
    return [
      for (final student in await getStudents(teacherId))
        ExportStudent(row: student, teacherName: teacher?.name ?? ''),
    ];
  }

  @override
  Future<List<ExportStudent>> getAllStudentsForExport() async => [
    for (final student in _students)
      ExportStudent(
        row: student,
        teacherName:
            _teachers
                .where((t) => t.id == student.teacherId)
                .firstOrNull
                ?.name ??
            '',
      ),
  ];

  @override
  Future<RenewalOutcome> renewStudent(String studentId, {DateTime? now}) async {
    final index = _students.indexWhere((student) => student.id == studentId);
    if (index < 0) throw const AppFailure('الطالب غير موجود.');
    final plan = planRenewal([_students[index]], now ?? DateTime.now());
    _apply(plan);
    return plan.outcome;
  }

  @override
  Future<RenewalOutcome> renewAllStudents(
    String teacherId, {
    DateTime? now,
  }) async {
    final plan = planRenewal(
      await getStudents(teacherId),
      now ?? DateTime.now(),
    );
    _apply(plan);
    return plan.outcome;
  }

  void _apply(RenewalPlan plan) {
    for (final move in plan.moves) {
      final index = _students.indexWhere(
        (student) => student.id == move.studentId,
      );
      // Only the end date is replaced; the row and its identity record
      // keep every other field exactly as they were.
      _students[index] = _students[index].copyWith(subscriptionEndsAt: move.to);
    }
  }

  @override
  Future<AddedTeacherCode> addCodeForTeacher(
    String teacherId, {
    String? packageId,
  }) async {
    final teacherIndex = _teachers.indexWhere(
      (teacher) => teacher.id == teacherId,
    );
    if (teacherIndex < 0) throw const AppFailure('المدرس غير موجود.');
    final teacher = _teachers[teacherIndex];
    final effectivePackageId = packageId ?? teacher.defaultPackageId;
    if (effectivePackageId == null || effectivePackageId.isEmpty) {
      throw const AppFailure(
        'اختر باقة المدرس أول مرة، وبعدها كل كود جديد هيدخلها تلقائيًا.',
      );
    }
    final package = _packages
        .where((p) => p.id == effectivePackageId)
        .firstOrNull;
    if (package == null) {
      throw const AppFailure('باقة المدرس غير موجودة؛ اختر باقة صالحة.');
    }
    if (packageId != null && packageId != teacher.defaultPackageId) {
      _teachers[teacherIndex] = AdminTeacherSummary(
        id: teacher.id,
        name: teacher.name,
        email: teacher.email,
        phone: teacher.phone,
        subject: teacher.subject,
        isActive: teacher.isActive,
        studentCount: teacher.studentCount,
        defaultPackageId: packageId,
      );
    }
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    final code = List.generate(
      8,
      (_) => alphabet[random.nextInt(alphabet.length)],
    ).join();
    final added = AddedTeacherCode(
      code: code,
      teacherId: teacherId,
      packageId: package.id,
      packageName: package.name,
    );
    createdCodes.add(added);
    return added;
  }
}
