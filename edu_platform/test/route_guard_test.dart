// Every line here is a path a role may not open. They used to live inside the
// router's redirect callback, where nothing could check them: a student could
// open the quiz editor and see a form whose save the rules would refuse.
import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/core/router/route_guard.dart';
import 'package:madarek/shared/models/app_user.dart';

const student = AppUser(id: 's1', name: 'طالب', role: UserRole.student);
const teacher = AppUser(id: 't1', name: 'مدرس', role: UserRole.teacher);

String? go(AppUser? user, String location) =>
    routeRedirect(user: user, location: location);

void main() {
  test('a signed-out visitor is sent to the login screen', () {
    expect(go(null, '/student/dashboard'), '/login');
    expect(go(null, '/lectures/l1/video'), '/login');
  });

  test('the public pages stay open when signed out', () {
    expect(go(null, '/privacy'), isNull);
    expect(go(null, '/student/register'), isNull);
    expect(go(null, '/login'), isNull);
  });

  test('a student cannot open the quiz editor', () {
    expect(go(student, '/lectures/l1/quizzes/new'), '/student');
  });

  test('a teacher can open the quiz editor', () {
    expect(go(teacher, '/lectures/l1/quizzes/new'), isNull);
  });

  test('a student can still take an assessment', () {
    expect(go(student, '/quizzes/q1'), isNull);
  });

  test('a teacher is kept out of the student area', () {
    expect(go(teacher, '/student/dashboard'), '/teacher');
  });

  test('each role lands on its own home', () {
    expect(go(student, '/'), '/student');
    expect(go(teacher, '/login'), '/teacher');
  });
}
