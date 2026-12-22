import 'dart:async';

import '../../../../core/error/exceptions.dart';
import '../../../../core/error/failures.dart';
import '../../../../shared/data/mock_data.dart';
import '../../../../shared/models/app_user.dart';
import '../../domain/repositories/auth_repository.dart';

class MockAuthRepository implements AuthRepository {
  final _authChanges = StreamController<AppUser?>.broadcast(sync: true);
  AppUser? _currentUser;

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield _currentUser;
    yield* _authChanges.stream;
  }

  @override
  Future<AppResult<AppUser>> login(String identifier, String password) async {
    if (password.isEmpty) {
      return const AppError(AppFailure('أدخل كلمة المرور للمتابعة.'));
    }

    try {
      final user = MockData.users.firstWhere(
        (user) =>
            user.id == identifier.trim() ||
            '${user.id}@madarek.com' == identifier.trim().toLowerCase(),
      );
      _currentUser = user;
      _authChanges.add(user);
      return AppSuccess(user);
    } on StateError {
      const exception = AuthenticationException('بيانات الدخول غير صحيحة.');
      return AppError(AppFailure(exception.message));
    }
  }

  @override
  Future<AppResult<AppUser>> loginWithCode(String code) async {
    final normalized = code.trim().toUpperCase();
    if (normalized.isEmpty) {
      return const AppError(AppFailure('اكتب كودك الأول.'));
    }
    try {
      // The mock limited admin signs in from the same code field, exactly
      // like the real one: one code, straight to their own dashboard.
      final user = normalized == 'ADMN2345'
          ? MockData.users.firstWhere(
              (user) => user.role == UserRole.limitedAdmin,
            )
          : MockData.users.firstWhere((user) => user.role == UserRole.student);
      _currentUser = user;
      _authChanges.add(user);
      return AppSuccess(user);
    } on StateError {
      return const AppError(
        AppFailure('الكود ده مش موجود. راجع الكود، ولو مش متأكد كلم مدرسك.'),
      );
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    if (!email.contains('@')) {
      throw const AppFailure('أدخل البريد الإلكتروني المسجّل لحسابك.');
    }
  }

  @override
  Future<void> logout() async {
    _currentUser = null;
    _authChanges.add(null);
  }
}
