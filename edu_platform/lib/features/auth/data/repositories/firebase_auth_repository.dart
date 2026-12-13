import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/device/device_binding.dart';
import '../../../../core/error/exceptions.dart';
import '../../../../core/error/failures.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/student_account.dart';
import '../../domain/repositories/auth_repository.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  Stream<AppUser?> authStateChanges() {
    return _auth.authStateChanges().asyncMap(
      (user) => user == null ? null : _readProfile(user),
    );
  }

  @override
  Future<AppResult<AppUser>> login(String identifier, String password) async {
    final normalizedIdentifier = identifier.trim();
    final isEmailLogin = normalizedIdentifier.contains('@');
    final email = isEmailLogin
        ? normalizedIdentifier
        : studentAuthEmail(normalizedIdentifier);

    User? user;
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      user = credential.user;
    } on FirebaseAuthException catch (exception) {
      return AppError(
        AppFailure(exception.message ?? 'تعذر تسجيل الدخول. تحقق من بياناتك.'),
      );
    }

    if (user == null) {
      return const AppError(AppFailure('تعذر التحقق من الحساب.'));
    }

    try {
      final profile = await _readProfile(user);
      final roleMatches = isEmailLogin
          ? profile.role == UserRole.admin || profile.role == UserRole.teacher
          : profile.role == UserRole.student;
      if (!roleMatches) {
        await _auth.signOut();
        return const AppError(
          AppFailure('نوع الحساب لا يتوافق مع بيانات تسجيل الدخول.'),
        );
      }

      // A student's code is the only credential they hold, so the account is
      // tied to one phone: the first phone binds it and any other is refused
      // with the way out (the teacher clears it).
      if (profile.role == UserRole.student) {
        final studentId = await _studentIdFor(user.uid);
        final outcome = await DeviceBindingService(
          firestore: _firestore,
        ).enforce(studentId: studentId, deviceId: await currentDeviceId());
        if (outcome == DeviceBindingOutcome.refused) {
          await _auth.signOut();
          return const AppError(AppFailure(deviceRefusedMessage));
        }
      }

      return AppSuccess(profile);
    } on FirebaseException catch (exception) {
      await _auth.signOut();
      return AppError(
        AppFailure(exception.message ?? 'تعذر الاتصال بخدمات برهان.'),
      );
    } on AppException catch (exception) {
      await _auth.signOut();
      return AppError(AppFailure(exception.message));
    }
  }

  Future<String> _studentIdFor(String uid) async {
    final snapshot = await _firestore.collection('users').doc(uid).get();
    final studentId = snapshot.data()?['studentId'];
    if (studentId is! String || studentId.isEmpty) {
      throw const AppFailure('تعذر العثور على حساب الطالب.');
    }
    return studentId;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    final normalizedEmail = email.trim();
    if (!normalizedEmail.contains('@') || normalizedEmail.length < 5) {
      throw const AppFailure('أدخل البريد الإلكتروني المسجّل لحسابك.');
    }
    try {
      await _auth.sendPasswordResetEmail(email: normalizedEmail);
    } on FirebaseAuthException catch (exception) {
      throw AppFailure(_passwordResetMessage(exception));
    }
  }

  String _passwordResetMessage(FirebaseAuthException exception) =>
      switch (exception.code) {
        'invalid-email' => 'البريد الإلكتروني غير صالح.',
        'user-not-found' => 'لا يوجد حساب مسجّل بهذا البريد الإلكتروني.',
        'user-disabled' => 'هذا الحساب موقوف. تواصل مع إدارة المنصة.',
        'too-many-requests' =>
          'محاولات كثيرة في وقت قصير. انتظر قليلًا ثم أعد المحاولة.',
        'network-request-failed' =>
          'تعذر الاتصال بالشبكة. تحقق من الإنترنت ثم أعد المحاولة.',
        _ =>
          exception.message ?? 'تعذر إرسال رابط إعادة تعيين كلمة المرور.',
      };

  @override
  Future<void> logout() => _auth.signOut();

  Future<AppUser> _readProfile(User user) async {
    final snapshot = await _firestore.collection('users').doc(user.uid).get();
    final data = snapshot.data();
    if (data == null) {
      throw const AuthenticationException(
        'لم يتم العثور على ملف الحساب في المنصة.',
      );
    }

    final roleValue = data['role'];
    final role = userRoleFromString(roleValue is String ? roleValue : null);
    if (role == null) {
      throw const AuthenticationException('دور الحساب غير صالح.');
    }

    return AppUser(
      id: user.uid,
      name: data['name'] is String
          ? data['name'] as String
          : user.displayName ?? user.email ?? '',
      role: role,
    );
  }
}
