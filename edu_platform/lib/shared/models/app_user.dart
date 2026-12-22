/// The owner's role stays `admin`, exactly as every existing account and
/// rule already has it. A limited admin is a separate role, never a flag on
/// `admin`: every existing `isAdmin()` arm in the Firestore rules therefore
/// stays owner-only, and the limited role only ever gains the arms written
/// for it by name. A limited admin whose status is not `active` is refused
/// by the rules everywhere and signed out by the app.
enum UserRole { admin, limitedAdmin, teacher, student }

UserRole? userRoleFromString(String? value) => switch (value) {
  'admin' => UserRole.admin,
  'limitedAdmin' => UserRole.limitedAdmin,
  'teacher' => UserRole.teacher,
  'student' => UserRole.student,
  _ => null,
};

extension UserRoleRoute on UserRole {
  String get route => switch (this) {
    UserRole.admin => '/admin',
    UserRole.limitedAdmin => '/limited-admin',
    UserRole.teacher => '/teacher',
    UserRole.student => '/student',
  };

  String get label => switch (this) {
    UserRole.admin => 'الإدارة',
    UserRole.limitedAdmin => 'أدمن محدود',
    UserRole.teacher => 'المدرس',
    UserRole.student => 'الطالب',
  };
}

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.role,
    this.status = 'active',
  });

  final String id;
  final String name;
  final UserRole role;

  /// `active` unless the owner suspended this limited admin. Other roles
  /// carry no status field and read as active, exactly as before.
  final String status;

  bool get isSuspendedLimitedAdmin =>
      role == UserRole.limitedAdmin && status != 'active';
}
