// Widget tests for Google sign-in beside email + password: the picker is
// faked through the login page callbacks, so cancellation, first-time
// completion, the same-email conflict and the teacher chooser are all
// exercised without a real Google account.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:madarek/core/providers/auth_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/app_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/auth/data/student_email_auth_service.dart';
import 'package:madarek/features/auth/presentation/pages/login_page.dart';
import 'package:madarek/features/auth/presentation/pages/student_email_registration_page.dart';
import 'package:madarek/shared/models/app_user.dart';

class _ChoicesService extends StudentEmailAuthService {
  _ChoicesService(this.choices) : super.forTest();

  final List<TeacherChoice> choices;

  @override
  Future<List<TeacherChoice>> teacherChoices() async => choices;
}

const _student = AppUser(id: 'u1', name: 'أحمد محمد', role: UserRole.student);

void main() {
  Widget page({
    GoogleSignInCallback? onGoogleSignIn,
    GoogleLinkCallback? onGoogleLink,
    List<TeacherChoice> choices = const [
      TeacherChoice(teacherId: 't1', label: 'أستاذ أحمد'),
    ],
  }) {
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => LoginPage(
            onGoogleSignIn: onGoogleSignIn,
            onGoogleLink: onGoogleLink,
          ),
        ),
        GoRoute(
          path: '/student',
          builder: (context, state) =>
              const Scaffold(body: Text('لوحة الطالب')),
        ),
        GoRoute(
          path: '/student/choose-teacher',
          builder: (context, state) => const Scaffold(body: Text('اختر مدرسك')),
        ),
        GoRoute(
          path: '/student/complete-google',
          builder: (context, state) {
            final extra = state.extra as ({String email, String? name});
            return Scaffold(body: Text('إكمال ${extra.email}'));
          },
        ),
      ],
    );
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(MockAuthRepository()),
        studentEmailAuthServiceProvider.overrideWithValue(
          _ChoicesService(choices),
        ),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }

  testWidgets('the Google button sits in the student gate', (tester) async {
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(find.text('تسجيل بحساب جوجل'), findsOneWidget);
    expect(find.text('إنشاء حساب بالإيميل'), findsOneWidget);
  });

  testWidgets('cancelling the picker stays on login, no error', (tester) async {
    await tester.pumpWidget(page(onGoogleSignIn: () async => null));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('google-sign-in-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('google-sign-in-button')));
    await tester.pumpAndSettle();
    expect(find.text('تسجيل بحساب جوجل'), findsOneWidget);
  });

  testWidgets('first time goes to completion with the Google email', (
    tester,
  ) async {
    await tester.pumpWidget(
      page(
        onGoogleSignIn: () async => const GoogleNeedsCompletion(
          email: 'student@gmail.com',
          displayName: 'أحمد محمد',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('google-sign-in-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('google-sign-in-button')));
    await tester.pumpAndSettle();
    expect(find.text('إكمال student@gmail.com'), findsOneWidget);
  });

  testWidgets('returning student with one teacher goes straight in', (
    tester,
  ) async {
    await tester.pumpWidget(
      page(onGoogleSignIn: () async => const GoogleSignedIn(_student)),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('google-sign-in-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('google-sign-in-button')));
    await tester.pumpAndSettle();
    expect(find.text('لوحة الطالب'), findsOneWidget);
  });

  testWidgets('returning student with two teachers chooses', (tester) async {
    await tester.pumpWidget(
      page(
        onGoogleSignIn: () async => const GoogleSignedIn(_student),
        choices: const [
          TeacherChoice(teacherId: 't1', label: 'أستاذ أحمد'),
          TeacherChoice(teacherId: 't2', label: 'أستاذة سارة'),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('google-sign-in-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('google-sign-in-button')));
    await tester.pumpAndSettle();
    expect(find.text('اختر مدرسك'), findsOneWidget);
  });

  testWidgets('same email with a password links instead of duplicating', (
    tester,
  ) async {
    String? linkedPassword;
    await tester.pumpWidget(
      page(
        onGoogleSignIn: () async => GoogleAccountConflict(
          email: 'student@gmail.com',
          credential: GoogleAuthProvider.credential(idToken: 'token'),
        ),
        onGoogleLink: (conflict, password) async {
          linkedPassword = password;
          return const GoogleSignedIn(_student);
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('google-sign-in-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('google-sign-in-button')));
    await tester.pumpAndSettle();
    expect(find.text('الإيميل ده مسجل قبل كده'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'secret123');
    await tester.tap(find.text('ربط حساب جوجل'));
    await tester.pumpAndSettle();
    expect(linkedPassword, 'secret123');
    expect(find.text('لوحة الطالب'), findsOneWidget);
  });

  testWidgets('completion form asks code and data, no password', (
    tester,
  ) async {
    StudentGoogleCompletionInput? submitted;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: StudentEmailRegistrationPage(
            googleEmail: 'student@gmail.com',
            googleName: 'أحمد محمد',
            onGoogleComplete: (input) async => submitted = input,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('student@gmail.com'), findsOneWidget);
    expect(find.textContaining('كلمة السر'), findsNothing);
    expect(find.text('كود التفعيل من مدرسك'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'كود التفعيل من مدرسك'),
      'ABCD2345',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'رقم تليفونك'),
      '01012345679',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'رقم ولي الأمر'),
      '01012345678',
    );
    await tester.scrollUntilVisible(
      find.byType(CheckboxListTile),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('terms-consent-checkbox')).first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('email-register-submit')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('email-register-submit')));
    await tester.pumpAndSettle();
    expect(submitted?.activationCode, 'ABCD2345');
    expect(submitted?.termsAccepted, isTrue);
    expect(find.textContaining('حسابك جاهز'), findsOneWidget);
  });
}
