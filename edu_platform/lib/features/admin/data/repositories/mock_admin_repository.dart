import 'dart:math';

import '../../../../core/error/failures.dart';
import '../../domain/models/admin_stats.dart';
import '../../domain/models/subscription_package.dart';
import '../../domain/models/teacher_profile.dart';
import '../../domain/repositories/admin_repository.dart';

class MockAdminRepository implements AdminRepository {
  MockAdminRepository({List<TeacherProfile>? teachers})
    : _teachers = List.of(teachers ?? _demoTeachers);

  final List<TeacherProfile> _teachers;

  static const _demoTeachers = [
    TeacherProfile(
      id: 'teacher-001',
      name: 'د. محمد أحمد',
      email: 'mohamed@example.com',
      phone: '01000000001',
      allowedGrades: [3],
      isActive: true,
      studentCount: 128,
      subject: 'رياضيات',
    ),
    TeacherProfile(
      id: 'teacher-002',
      name: 'أ. منى إبراهيم',
      email: 'mona@example.com',
      phone: '01000000002',
      allowedGrades: [2, 3],
      isActive: true,
      studentCount: 84,
    ),
  ];

  final List<SubscriptionPackage> _packages = [
    const SubscriptionPackage(
      id: 'package-30',
      name: 'باقة شهر',
      codeCount: 100,
      durationDays: 30,
      price: 500,
    ),
    const SubscriptionPackage(
      id: 'package-90',
      name: 'باقة ترم',
      codeCount: 300,
      durationDays: 90,
      price: 1200,
    ),
  ];

  @override
  Future<AdminStats> getStats() async => AdminStats(
    totalTeachers: _teachers.length,
    totalStudents: _teachers.fold(
      0,
      (total, teacher) => total + teacher.studentCount,
    ),
  );

  @override
  Future<TeacherPage> getTeachers({
    int pageSize = AdminRepository.pageSize,
    String? cursor,
  }) async {
    final start = cursor == null
        ? 0
        : _teachers.indexWhere((teacher) => teacher.id == cursor) + 1;
    final from = start < 0 ? _teachers.length : start;
    final slice = _teachers.skip(from).take(pageSize).toList();
    return TeacherPage(
      teachers: List.unmodifiable(slice),
      hasMore: from + slice.length < _teachers.length,
      cursor: slice.isEmpty ? cursor : slice.last.id,
    );
  }

  @override
  Future<TeacherProfile> saveTeacher({
    String? teacherId,
    required String name,
    required String email,
    required String phone,
    required List<int> allowedGrades,
    String? initialPassword,
    String subject = '',
  }) async {
    final index = _teachers.indexWhere((teacher) => teacher.id == teacherId);
    final previous = index < 0 ? null : _teachers[index];
    final teacher = TeacherProfile(
      id: previous?.id ?? 'teacher-${_teachers.length + 1}',
      name: name.trim(),
      email: email.trim(),
      phone: phone.trim(),
      subject: subject.trim(),
      allowedGrades: List.unmodifiable(allowedGrades),
      isActive: previous?.isActive ?? true,
      studentCount: previous?.studentCount ?? 0,
    );
    if (index < 0) {
      _teachers.add(teacher);
    } else {
      _teachers[index] = teacher;
    }
    return teacher;
  }

  @override
  Future<List<SubscriptionPackage>> getPackages() async =>
      List.unmodifiable(_packages);

  @override
  Future<SubscriptionPackage> createPackage({
    required String name,
    required int codeCount,
    required int durationDays,
    required double price,
  }) async {
    final package = SubscriptionPackage(
      id: 'package-${_packages.length + 1}',
      name: name.trim(),
      codeCount: codeCount,
      durationDays: durationDays,
      price: price,
    );
    _packages.add(package);
    return package;
  }

  @override
  Future<void> deletePackage(String packageId) async {
    _packages.removeWhere((package) => package.id == packageId);
  }

  @override
  Future<void> setTeacherArchived({
    required String teacherId,
    required bool archived,
  }) async {
    final index = _teachers.indexWhere((teacher) => teacher.id == teacherId);
    if (index < 0) throw const AppFailure('المدرس غير موجود.');
    _teachers[index] = _teachers[index].copyWith(isActive: !archived);
  }

  @override
  Future<List<String>> generateCodes({
    required String teacherId,
    required String packageId,
    required int count,
  }) async {
    if (count < 1) {
      throw const AppFailure('عدد الأكواد لازم يكون ١ على الأقل.');
    }
    if (!_teachers.any((teacher) => teacher.id == teacherId) ||
        !_packages.any((package) => package.id == packageId)) {
      throw const AppFailure('اختر مدرسًا وباقة صالحين.');
    }
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    final codes = <String>{};
    while (codes.length < count) {
      codes.add(
        List.generate(
          8,
          (_) => alphabet[random.nextInt(alphabet.length)],
        ).join(),
      );
    }
    return codes.toList(growable: false);
  }
}
