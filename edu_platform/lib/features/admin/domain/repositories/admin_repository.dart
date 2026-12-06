import '../models/admin_stats.dart';
import '../models/subscription_package.dart';
import '../models/teacher_profile.dart';

abstract interface class AdminRepository {
  Future<AdminStats> getStats();

  Future<List<TeacherProfile>> getTeachers();

  Future<TeacherProfile> saveTeacher({
    String? teacherId,
    required String name,
    required String email,
    required String phone,
    required List<int> allowedGrades,
    String? initialPassword,
  });

  Future<List<SubscriptionPackage>> getPackages();

  Future<SubscriptionPackage> createPackage({
    required String name,
    required int codeCount,
    required int durationDays,
    required double price,
  });

  Future<List<String>> generateCodes({
    required String teacherId,
    required String packageId,
  });

  Future<int> ensureDemoLectureSeeded({required String teacherName});
}
