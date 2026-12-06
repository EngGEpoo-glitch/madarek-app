import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/chat/presentation/pages/chat_bot_page.dart';
import '../../features/account/presentation/pages/delete_account_page.dart';
import '../../features/chat/presentation/pages/lecture_tutor_page.dart';
import '../../features/admin/presentation/pages/admin_dashboard.dart';
import '../../features/auth/presentation/pages/forgot_password_page.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/auth/presentation/pages/splash_page.dart';
import '../../features/grading/presentation/pages/grade_submission_page.dart';
import '../../features/honor_roll/presentation/pages/honor_roll_page.dart';
import '../../features/questions/presentation/pages/teacher_questions_page.dart';
import '../../features/reports/presentation/pages/parent_reports_page.dart';
import '../../features/grading/presentation/pages/grading_queue_page.dart';
import '../../features/legal/presentation/pages/privacy_policy_page.dart';
import '../../features/lecture/presentation/pages/lecture_details_page.dart';
import '../../features/lecture/presentation/pages/create_quiz_page.dart';
import '../../features/lecture/presentation/pages/take_quiz_page.dart';
import '../../features/lecture/presentation/pages/lecture_video_player_page.dart';
import '../../features/student/presentation/pages/student_dashboard.dart';
import '../../features/student/presentation/pages/student_results_page.dart';
import '../../features/student/presentation/pages/student_registration_page.dart';
import '../../features/support/presentation/pages/my_reports_page.dart';
import '../../features/support/presentation/pages/support_queue_page.dart';
import '../../features/teacher/presentation/pages/teacher_dashboard.dart';
import '../../features/teacher/presentation/pages/lecture_editor_page.dart';
import '../providers/auth_provider.dart';
import '../../shared/models/app_user.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.listen(
    authControllerProvider,
    (previous, next) => refreshNotifier.refresh(),
  );

  final router = GoRouter(
    initialLocation: '/splash',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final user = ref.read(authControllerProvider);
      final location = state.matchedLocation;
      final isEntryPage =
          location == '/splash' ||
          location == '/login' ||
          location == '/forgot-password' ||
          location == '/student/register' ||
          location == '/privacy';

      if (user == null) {
        return isEntryPage ? null : '/login';
      }

      if (isEntryPage || location == '/') {
        return user.role.route;
      }

      final isRoleRoute =
          location == user.role.route ||
          location.startsWith('${user.role.route}/');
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
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const SplashPage()),
      GoRoute(path: '/splash', builder: (context, state) => const SplashPage()),
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      GoRoute(
        path: '/privacy',
        builder: (context, state) => const PrivacyPolicyPage(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordPage(),
      ),
      GoRoute(
        path: '/student/register',
        builder: (context, state) => const StudentRegistrationPage(),
      ),
      GoRoute(
        path: '/teacher/lectures/new',
        builder: (context, state) => const LectureEditorPage(),
      ),
      GoRoute(
        path: '/lectures/:lectureId/quizzes/new',
        builder: (context, state) =>
            CreateQuizPage(lectureId: state.pathParameters['lectureId']!),
      ),
      GoRoute(
        path: '/quizzes/:quizId',
        builder: (context, state) =>
            TakeQuizPage(quizId: state.pathParameters['quizId']!),
      ),
      GoRoute(
        path: '/chat/ai-tutor',
        builder: (context, state) => const ChatBotPage(
          chatTitle: 'اسأل المدرس الذكي',
          systemPrompt: 'أنت مدرس خبير. أجب على أسئلة الطالب بناءً على محتوى الفيديو التعليمي.',
        ),
      ),
      GoRoute(
        path: '/chat/technical-support',
        builder: (context, state) => const ChatBotPage(
          chatTitle: 'الدعم الفني',
          systemPrompt: 'أنت مساعد دعم فني. ساعد الطالب في حل أي مشكلة تقنية.',
          enableEscalation: true,
        ),
      ),
      GoRoute(
        path: '/lectures/:lectureId/video',
        builder: (context, state) {
          final args = state.extra;
          return LectureVideoPlayerPage(
            arguments: args is VideoPlayerRouteArgs
                ? args
                : VideoPlayerRouteArgs(
                    lectureId: state.pathParameters['lectureId']!,
                    videoUrl: '',
                    trackProgress: false,
                  ),
          );
        },
      ),
      GoRoute(
        path: '/lectures/:lectureId/tutor',
        builder: (context, state) => LectureTutorPage(
          lectureId: state.pathParameters['lectureId']!,
        ),
      ),
      GoRoute(
        path: '/lectures/:lectureId',
        builder: (context, state) =>
            LectureDetailsPage(lectureId: state.pathParameters['lectureId']!),
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) => const AdminDashboard(),
      ),
      GoRoute(
        path: '/admin/support',
        builder: (context, state) =>
            const SupportQueuePage(role: UserRole.admin),
      ),
      GoRoute(
        path: '/teacher',
        builder: (context, state) => const TeacherDashboard(),
      ),
      GoRoute(
        path: '/teacher/grading',
        builder: (context, state) => const GradingQueuePage(),
      ),
      GoRoute(
        path: '/teacher/grading/:submissionId',
        builder: (context, state) => GradeSubmissionPage(
          submissionId: state.pathParameters['submissionId']!,
        ),
      ),
      GoRoute(
        path: '/teacher/questions',
        builder: (context, state) => const TeacherQuestionsPage(),
      ),
      GoRoute(
        path: '/teacher/reports',
        builder: (context, state) => const ParentReportsPage(),
      ),
      GoRoute(
        path: '/teacher/honor-roll',
        builder: (context, state) => const HonorRollPage(),
      ),
      GoRoute(
        path: '/teacher/support',
        builder: (context, state) =>
            const SupportQueuePage(role: UserRole.teacher),
      ),
      GoRoute(
        path: '/student',
        builder: (context, state) => const StudentDashboard(),
      ),
      GoRoute(
        path: '/student/results',
        builder: (context, state) => const StudentResultsPage(),
      ),
      GoRoute(
        path: '/account/delete',
        builder: (context, state) => const DeleteAccountPage(),
      ),
      GoRoute(
        path: '/student/support',
        builder: (context, state) => const MyReportsPage(),
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    refreshNotifier.dispose();
  });

  return router;
});
