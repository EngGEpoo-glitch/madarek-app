import '../../../../core/error/failures.dart';
import '../../../../shared/models/app_user.dart';

abstract interface class AuthRepository {
  Stream<AppUser?> authStateChanges();

  Future<AppResult<AppUser>> login(String identifier, String password);

  /// Sends the password-reset link Firebase Auth emails to [email].
  /// Throws [AppFailure] when the address cannot be used.
  Future<void> sendPasswordResetEmail(String email);

  Future<void> logout();
}
