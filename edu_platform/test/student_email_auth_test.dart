// Widget and unit tests for student email registration and the teacher
// chooser. No goldens: behaviour only, so no new golden images are needed.
import 'package:madarek/features/auth/data/student_email_auth_service.dart';
import 'package:madarek/features/auth/presentation/pages/add_teacher_code_page.dart';
import 'package:madarek/features/auth/presentation/pages/resend_verification_page.dart';
import 'package:madarek/features/auth/presentation/pages/student_email_registration_page.dart';
import 'package:madarek/features/auth/presentation/pages/teacher_chooser_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

StudentEmailRegistrationInput input({bool termsAccepted = true}) {
  return StudentEmailRegistrationInput(
    name: 'أحمد محمد',
    email: 'student@example.com',
    password: 'long-enough',
    activationCode: 'ABCD2345',
    studentPhone: '+201012345679',
    parentPhone: '+201012345678',
    parentPhoneCountry: 'EG',
    grade: 3,
    termsAccepted: termsAccepted,
  );
}

void main() {
  group('teacher entry decision', () {
    test('no teacher goes nowhere', () {
      expect(decideTeacherEntry(const []), TeacherEntryDecision.none);
    });

    test('one teacher is direct', () {
      expect(
        decideTeacherEntry(const [
          TeacherChoice(teacherId: 't1', label: 'مدرسك'),
        ]),
        TeacherEntryDecision.direct,
      );
    });

    test('more than one teacher shows the chooser', () {
      expect(
        decideTeacherEntry(const [
          TeacherChoice(teacherId: 't1', label: 'أ'),
          TeacherChoice(teacherId: 't2', label: 'ب'),
        ]),
        TeacherEntryDecision.choose,
      );
    });
  });

  group('registration validation', () {
    test('missing consent is refused', () {
      expect(
        validateStudentEmailRegistration(input(termsAccepted: false)),
        isNotNull,
      );
    });

    test('complete input with consent passes', () {
      expect(validateStudentEmailRegistration(input()), isNull);
    });

    test('local phone is normalized to international form', () {
      expect(normalizePhone('01012345678', '+20'), '+201012345678');
      expect(normalizePhone('+20 101 234 5678', '+20'), '+201012345678');
    });
  });

  testWidgets('chooser lists every teacher and reports the tap', (
    tester,
  ) async {
    TeacherChoice? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: TeacherChooserPage(
          choices: const [
            TeacherChoice(teacherId: 't1', label: 'أستاذ أحمد'),
            TeacherChoice(teacherId: 't2', label: 'أستاذة سارة'),
          ],
          onSelected: (choice) => selected = choice,
        ),
      ),
    );
    expect(find.text('أستاذ أحمد'), findsOneWidget);
    expect(find.text('أستاذة سارة'), findsOneWidget);
    await tester.tap(find.text('أستاذة سارة'));
    expect(selected?.teacherId, 't2');
  });

  testWidgets('submit stays disabled until consent is given', (tester) async {
    var submitted = false;
    await tester.pumpWidget(
      MaterialApp(
        home: StudentEmailRegistrationPage(
          onRegister: (_) async => submitted = true,
        ),
      ),
    );
    final submit = find.byKey(const Key('email-register-submit'));
    await tester.scrollUntilVisible(
      submit,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);

    final consent = find.byKey(const Key('terms-consent-checkbox'));
    await tester.scrollUntilVisible(
      consent,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(consent);
    await tester.pump();
    await tester.scrollUntilVisible(
      submit,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
    expect(submitted, isFalse);
  });

  testWidgets('chooser offers adding another teacher', (tester) async {
    var addTapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: TeacherChooserPage(
          choices: const [
            TeacherChoice(teacherId: 't1', label: 'أستاذ أحمد'),
            TeacherChoice(teacherId: 't2', label: 'أستاذة سارة'),
          ],
          onSelected: (_) {},
          onAddTeacher: () => addTapped = true,
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('chooser-add-teacher')));
    expect(addTapped, isTrue);
  });

  testWidgets('resend verification sends and confirms', (tester) async {
    String? sentEmail;
    await tester.pumpWidget(
      MaterialApp(
        home: ResendVerificationPage(
          initialEmail: 'student@example.com',
          onResend: (email, password) async => sentEmail = email,
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).last, 'long-enough');
    await tester.tap(find.byKey(const Key('resend-verification-submit')));
    await tester.pumpAndSettle();
    expect(sentEmail, 'student@example.com');
    expect(find.textContaining('بعتنا لينك تفعيل جديد'), findsOneWidget);
    expect(
      find.byKey(const Key('resend-verification-back-to-login')),
      findsOneWidget,
    );
  });

  testWidgets('resend verification shows the service error', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ResendVerificationPage(
          initialEmail: 'student@example.com',
          onResend: (_, _) async => throw const StudentEmailAuthException(
            'إيميلك متفعل بالفعل، ادخل على طول.',
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).last, 'long-enough');
    await tester.tap(find.byKey(const Key('resend-verification-submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('متفعل بالفعل'), findsOneWidget);
  });

  testWidgets('add teacher code links and offers the chooser', (tester) async {
    String? sentCode;
    await tester.pumpWidget(
      MaterialApp(
        home: AddTeacherCodePage(onAdd: (code) async => sentCode = code),
      ),
    );
    await tester.enterText(find.byType(TextField), 'efgh3456');
    await tester.tap(find.byKey(const Key('add-teacher-code-submit')));
    await tester.pumpAndSettle();
    expect(sentCode, 'EFGH3456');
    expect(find.byKey(const Key('add-teacher-code-choose')), findsOneWidget);
  });

  testWidgets('add teacher code shows used/expired errors clearly', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AddTeacherCodePage(
          onAdd: (_) async => throw const StudentEmailAuthException(
            'الكود ده منتهي. كلم مدرسك يديك كود جديد.',
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'EFGH3456');
    await tester.tap(find.byKey(const Key('add-teacher-code-submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('منتهي'), findsOneWidget);
  });
}
