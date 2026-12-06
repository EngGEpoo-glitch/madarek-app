enum UserRole { admin, teacher, student }

UserRole? userRoleFromString(String? value) => switch (value) {
  'admin' => UserRole.admin,
  'teacher' => UserRole.teacher,
  'student' => UserRole.student,
  _ => null,
};

extension UserRoleRoute on UserRole {
  String get route => switch (this) {
    UserRole.admin => '/admin',
    UserRole.teacher => '/teacher',
    UserRole.student => '/student',
  };

  String get label => switch (this) {
    UserRole.admin => 'الإدارة',
    UserRole.teacher => 'المدرس',
    UserRole.student => 'الطالب',
  };
}

class AppUser {
  const AppUser({required this.id, required this.name, required this.role});

  final String id;
  final String name;
  final UserRole role;
}
