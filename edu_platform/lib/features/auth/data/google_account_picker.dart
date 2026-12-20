import 'package:google_sign_in/google_sign_in.dart';

import 'student_email_auth_service.dart';

/// The Google account the student picked on their phone, reduced to what
/// Firebase Auth needs: the ID token proves the account, and the email and
/// name prefill the first-time completion form.
class GoogleAccountChoice {
  const GoogleAccountChoice({
    required this.idToken,
    required this.email,
    this.displayName,
  });

  final String idToken;
  final String email;
  final String? displayName;
}

/// Shows the phone's Google accounts and returns the chosen one, or null
/// when the student cancels. Behind an interface so widget tests can fake
/// the picker, the cancellation and the conflict without a real account.
abstract interface class GoogleAccountPicker {
  Future<GoogleAccountChoice?> pick();
}

class DeviceGoogleAccountPicker implements GoogleAccountPicker {
  bool _initialized = false;

  @override
  Future<GoogleAccountChoice?> pick() async {
    final signIn = GoogleSignIn.instance;
    try {
      if (!_initialized) {
        // No client id in Dart: on Android the google-services.json web
        // OAuth client (client_type 3, created when the Google provider
        // is enabled in the Firebase console) supplies it through the
        // google-services Gradle plugin.
        await signIn.initialize();
        _initialized = true;
      }
      final account = await signIn.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const StudentEmailAuthException(
          'تعذر التأكد من حساب جوجل. حاول تاني، ولو استمرت المشكلة ادخل بإيميلك وكلمة السر.',
        );
      }
      return GoogleAccountChoice(
        idToken: idToken,
        email: account.email,
        displayName: account.displayName,
      );
    } on GoogleSignInException catch (error) {
      // Cancelling the account picker is a choice, not an error: the
      // student stays on the login screen with nothing to fix.
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      throw const StudentEmailAuthException(
        'تعذر فتح حسابات جوجل على الموبايل. اتأكد من الإنترنت وحاول تاني، أو ادخل بإيميلك وكلمة السر.',
      );
    }
  }
}
