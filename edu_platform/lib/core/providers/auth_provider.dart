import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../features/auth/data/student_email_auth_service.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../../shared/models/app_user.dart';
import '../data/user_profile_cache.dart';
import 'repository_providers.dart';

final studentEmailAuthServiceProvider = Provider<StudentEmailAuthService>(
  (ref) => StudentEmailAuthService(),
);

final authStateProvider = StreamProvider<AppUser?>(
  (ref) => ref.watch(authRepositoryProvider).authStateChanges(),
);

class AuthController extends StateNotifier<AppUser?> {
  AuthController(this._repository) : super(null);

  final AuthRepository _repository;

  void syncUser(AppUser? user) => state = user;

  Future<void> login(String identifier, String password) async {
    final result = await _repository.login(identifier, password);
    result.fold<void>(
      onSuccess: (user) => state = user,
      onFailure: (failure) => throw failure,
    );
  }

  /// Signs a student in with their activation code alone.
  Future<void> loginWithCode(String code) async {
    final result = await _repository.loginWithCode(code);
    result.fold<void>(
      onSuccess: (user) => state = user,
      onFailure: (failure) => throw failure,
    );
  }

  Future<void> logout() async {
    await _repository.logout();
    // The next session must not read the previous account's role or student id.
    userProfileCache.clear();
    studentDocCache.clear();
    state = null;
  }
}

final authControllerProvider = StateNotifierProvider<AuthController, AppUser?>((
  ref,
) {
  final controller = AuthController(ref.watch(authRepositoryProvider));
  ref.listen(authStateProvider, (previous, next) {
    next.whenData(controller.syncUser);
  });
  return controller;
});
