import '../../../../core/error/failures.dart';
import '../../../../shared/models/app_user.dart';

abstract interface class AuthRepository {
  Stream<AppUser?> authStateChanges();

  Future<AppResult<AppUser>> login(String identifier, String password);

  /// Signs a student in with the activation code alone.
  ///
  /// The code is the only thing a student holds, so it is also their way back
  /// in on the phone it is bound to. The account is found from the code, and
  /// the same device and plan checks run as on any other sign-in.
  Future<AppResult<AppUser>> loginWithCode(String code);

  /// Sends the password-reset link Firebase Auth emails to [email].
  /// Throws [AppFailure] when the address cannot be used.
  Future<void> sendPasswordResetEmail(String email);

  Future<void> logout();
}
