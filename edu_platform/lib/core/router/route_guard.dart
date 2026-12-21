import '../../shared/models/app_user.dart';

/// Where a request should go instead of [location], or null when it may open.
///
/// This lives outside the router so the rules can be tested as rules: every
/// path a role may not open is a decision, and a decision that is only exercised
/// by tapping through the app is a decision nobody checks.
///
/// [location] is the matched location, so `/lectures/l1/quizzes/new` arrives
/// with its parameters already filled in.
String? routeRedirect({required AppUser? user, required String location}) {
  const entryPages = {
    '/splash',
    '/login',
    '/forgot-password',
    '/student/register',
    '/student/register-email',
    '/student/resend-verification',
    '/privacy',
  };
  final isEntryPage = entryPages.contains(location);

  if (user == null) {
    return isEntryPage ? null : '/login';
  }

  if (isEntryPage || location == '/') {
    return user.role.route;
  }

  // Writing an assessment is the teacher's job. A student opening the editor
  // could do nothing with it, because the rules refuse the write, but the
  // screen should never be reachable in the first place.
  if ((location.endsWith('/quizzes/new') || location.endsWith('/edit')) &&
      location.contains('/quizzes/') &&
      user.role != UserRole.teacher) {
    return user.role.route;
  }

  final isRoleRoute =
      location == user.role.route || location.startsWith('${user.role.route}/');
  final isLectureRoute =
      location.startsWith('/lectures/') &&
      (user.role == UserRole.teacher || user.role == UserRole.student);
  final isQuizRoute =
      location.startsWith('/quizzes/') && user.role == UserRole.student;
  final isChatRoute =
      location.startsWith('/chat/') &&
      (user.role == UserRole.teacher || user.role == UserRole.student);
  if (!isRoleRoute && !isLectureRoute && !isQuizRoute && !isChatRoute) {
    return user.role.route;
  }

  return null;
}
