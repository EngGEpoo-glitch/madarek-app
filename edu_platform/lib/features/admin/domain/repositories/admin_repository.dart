import '../models/admin_stats.dart';
import '../models/subscription_package.dart';
import '../models/teacher_profile.dart';

/// One page of teachers for the admin's list.
class TeacherPage {
  const TeacherPage({
    required this.teachers,
    required this.hasMore,
    this.cursor,
  });

  final List<TeacherProfile> teachers;
  final bool hasMore;
  final String? cursor;
}

abstract interface class AdminRepository {
  /// How many teachers one page holds unless a caller asks for another size.
  static const pageSize = 50;

  Future<AdminStats> getStats();

  /// One page of teachers, with the number of students each one has. Pass the
  /// [cursor] of the previous page to read the next one.
  Future<TeacherPage> getTeachers({int pageSize, String? cursor});

  Future<TeacherProfile> saveTeacher({
    String? teacherId,
    required String name,
    required String email,
    required String phone,
    required List<int> allowedGrades,
    String? initialPassword,
    String subject = '',
  });

  Future<List<SubscriptionPackage>> getPackages();

  /// Deletes a package. Codes already issued from it keep working: each
  /// code carries its own duration, so deleting the package only stops
  /// new codes being issued from it.
  Future<void> deletePackage(String packageId);

  /// Archives a teacher (status archived) or restores them (status
  /// active). Nothing is deleted: the teacher, their students and their
  /// work all stay, and restoring brings the teacher back as they were.
  Future<void> setTeacherArchived({
    required String teacherId,
    required bool archived,
  });

  Future<SubscriptionPackage> createPackage({
    required String name,
    required int codeCount,
    required int durationDays,
    required double price,
  });

  /// Generates exactly [count] activation codes for a teacher and package.
  /// The admin chooses the count, from 1 upward with no ceiling and no
  /// automatic preset; large counts are written in chunks (see
  /// code_batches.dart). Each code must be activated within seven days.
  /// If a chunk fails after earlier chunks landed, the codes that were
  /// created are returned so the admin can see exactly what exists.
  Future<List<String>> generateCodes({
    required String teacherId,
    required String packageId,
    required int count,
  });
}
