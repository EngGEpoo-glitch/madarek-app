import '../../../../core/error/failures.dart';
import '../../../../shared/models/app_user.dart';

abstract interface class AuthRepository {
  Stream<AppUser?> authStateChanges();

  Future<AppResult<AppUser>> login(String identifier, String password);

  Future<void> logout();
}
