import '../models/app_user.dart';
import '../models/lecture.dart';

abstract final class MockData {
  static const users = [
    AppUser(id: 'admin-001', name: 'مدير المنصة', role: UserRole.admin),
    AppUser(id: 'teacher-001', name: 'د. محمد أحمد', role: UserRole.teacher),
    AppUser(id: 'student-001', name: 'أحمد محمد', role: UserRole.student),
  ];

  static const lectures = [
    Lecture(id: 'lecture-001', title: 'مقدمة في الأحياء'),
    Lecture(id: 'lecture-002', title: 'تركيب الخلية ووظائفها'),
    Lecture(id: 'lecture-003', title: 'الدورة الدموية في الإنسان'),
  ];
}
