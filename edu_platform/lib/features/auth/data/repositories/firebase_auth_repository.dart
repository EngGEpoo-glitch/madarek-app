import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/data/user_profile_cache.dart';
import '../../../../core/device/device_binding.dart';
import '../../../../core/error/exceptions.dart';
import '../../../../core/error/failures.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/student_account.dart';
import '../../domain/repositories/auth_repository.dart';

/// The one refusal a code typed into the student code field ever gets when
/// it does not open an account: a wrong code, a suspended limited admin's
/// code and a code whose account no longer matches all read exactly the
/// same, so the field never reveals that limited-admin codes exist.
const codeNotFoundMessage =
    'الكود ده مش موجود. راجع الكود، ولو مش متأكد كلم مدرسك.';

/// Whether a refused student-code lookup should fall through to the
/// limited-admin lookup. The rules refuse a `get` on `codes/{code}` when
/// no such student code exists (the allow arms read `resource.data`, and
/// there is no resource), so a limited admin's code — which by design is
/// not a student code — arrives here as permission-denied, not as an
/// empty snapshot. Only that refusal falls through; a network failure
/// proves nothing about the code and stays a connection error.
bool shouldTryAdminCode(String? firebaseErrorCode) =>
    firebaseErrorCode == 'permission-denied';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  Stream<AppUser?> authStateChanges() {
    return _auth.authStateChanges().asyncMap((user) async {
      if (user == null) return null;
      if (await _isUnverifiedEmailStudent(user)) {
        await _auth.signOut();
        return null;
      }
      // A first-time Google account is signed in before the platform
      // profile exists, while the student completes registration once.
      // That is a pending registration, not a broken account: report no
      // user yet and keep the session for the completion form.
      final profile = await userProfileCache.profileFor(_firestore, user.uid);
      if (profile.isEmpty) return null;
      final appUser = await _readProfile(user);
      // A suspended limited admin keeps no session: the rules already
      // refuse every privileged read/write, and restoring the app must not
      // quietly hand the dashboard back.
      if (appUser.isSuspendedLimitedAdmin) {
        await _auth.signOut();
        return null;
      }
      return appUser;
    });
  }

  /// True for a student who registered with a real email and has not
  /// clicked the verification link yet. Legacy code accounts sign in with
  /// a synthetic address and are never blocked here. Blocking on the stream
  /// as well as in [login] means an app restart cannot bypass verification.
  ///
  /// The email itself lives in students/{id}/private/contact (admin/owner
  /// and the student only; the teacher reads the student document for the
  /// parent number). The terms-consent stamp on the student document is
  /// the marker of an email registration, so no private read is needed to
  /// recognise one; the private read is only a cross-check for accounts
  /// registered before that marker existed.
  Future<bool> _isUnverifiedEmailStudent(User user) async {
    final email = user.email;
    if (user.emailVerified || email == null || email.endsWith('@madarek.com')) {
      return false;
    }
    try {
      final studentId = await _studentIdFor(user.uid);
      final snapshot = await _firestore
          .collection('students')
          .doc(studentId)
          .get();
      final data = snapshot.data();
      if (data == null) return false;
      if (data.containsKey('termsAcceptedAt')) return true;
      if (data['email'] == email) return true;
      final contact = await _firestore
          .collection('students')
          .doc(studentId)
          .collection('private')
          .doc('contact')
          .get();
      return contact.data()?['email'] == email;
    } on AppFailure {
      return false; // Not a student profile (teacher/admin): unchanged.
    } on FirebaseException {
      return false;
    }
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
      // A student whose email is verified signs in with that email and their
      // code as the password; teachers and admins use email as before. The
      // bare-identifier form stays student-only.
      if (profile.isSuspendedLimitedAdmin) {
        await _auth.signOut();
        return const AppError(AppFailure('الحساب ده موقوف. كلم إدارة المنصة.'));
      }
      final roleMatches = isEmailLogin
          ? true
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
        if (await _isUnverifiedEmailStudent(user)) {
          await _auth.signOut();
          return const AppError(UnverifiedEmailFailure());
        }
        final studentId = await _studentIdFor(user.uid);
        final outcome = await DeviceBindingService(firestore: _firestore)
            .enforce(studentId: studentId, deviceId: await currentDeviceId());
        if (outcome == DeviceBindingOutcome.refused) {
          await _auth.signOut();
          return const AppError(AppFailure(deviceRefusedMessage));
        }
        final planError = await _planRefusal(studentId);
        if (planError != null) {
          await _auth.signOut();
          return AppError(AppFailure(planError));
        }
        await _markEmailVerifiedIfNeeded(user, studentId);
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
    final data = await userProfileCache.profileFor(_firestore, uid);
    final studentId = data['studentId'];
    if (studentId is! String || studentId.isEmpty) {
      throw const AppFailure('تعذر العثور على حساب الطالب.');
    }
    return studentId;
  }

  @override
  Future<AppResult<AppUser>> loginWithCode(String code) async {
    final normalizedCode = code.trim().toUpperCase();
    if (normalizedCode.isEmpty) {
      return const AppError(AppFailure('اكتب كودك الأول.'));
    }

    // The code is the credential, so the account is found from it. The rules
    // allow reading a code that was already spent for exactly this.
    DocumentSnapshot<Map<String, dynamic>> snapshot;
    try {
      snapshot = await _firestore.collection('codes').doc(normalizedCode).get();
    } on FirebaseException catch (error) {
      // Not a student code the rules will show us. A limited admin signs
      // in from this same field, and their code is refused here precisely
      // because it is not in `codes` — that refusal is the signal to try
      // the admin lookup, not a dead end. A wrong code takes the same
      // path and gets the same generic refusal at the end of it.
      if (shouldTryAdminCode(error.code)) {
        return _loginWithAdminCode(normalizedCode);
      }
      return const AppError(
        AppFailure('تعذر التحقق من الكود. اتأكد من الإنترنت وحاول تاني.'),
      );
    }

    final data = snapshot.data();
    if (data == null) {
      // Not a student code. A limited admin signs in from this same field
      // with the code the owner gave them; their lookup document lives in
      // adminCodes, and the rules keep the two code spaces from colliding.
      return _loginWithAdminCode(normalizedCode);
    }
    final studentId = data['studentId'];
    if (data['isUsed'] != true || studentId is! String || studentId.isEmpty) {
      return const AppError(
        AppFailure(
          'الكود ده لسه ما اتربطش بحساب. اعمل حساب جديد بالكود من شاشة «إنشاء حساب طالب».',
        ),
      );
    }

    // The sign-in password is the code the account was created with, and
    // nothing else. A renewal code extends the plan but is not a password: the
    // student signs in with their original code, which is the only credential
    // the account has.
    User? user;
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: studentAuthEmail(studentId),
        password: normalizedCode,
      );
      user = credential.user;
    } on FirebaseAuthException catch (error) {
      return AppError(
        AppFailure(
          error.code == 'network-request-failed'
              ? 'تعذر الاتصال. اتأكد من الإنترنت وحاول تاني.'
              : 'الكود ده مش متطابق مع الحساب. كلم مدرسك يتأكد منه.',
        ),
      );
    }
    if (user == null) {
      return const AppError(AppFailure('تعذر التحقق من الحساب.'));
    }
    try {
      final profile = await _readProfile(user);
      if (profile.role != UserRole.student) {
        await _auth.signOut();
        return const AppError(
          AppFailure('نوع الحساب لا يتوافق مع بيانات تسجيل الدخول.'),
        );
      }

      // One phone per code, and the plan has to still be running.
      final outcome = await DeviceBindingService(firestore: _firestore)
          .enforce(studentId: studentId, deviceId: await currentDeviceId());
      if (outcome == DeviceBindingOutcome.refused) {
        await _auth.signOut();
        return const AppError(AppFailure(deviceRefusedMessage));
      }

      final planError = await _planRefusal(studentId);
      if (planError != null) {
        await _auth.signOut();
        return AppError(AppFailure(planError));
      }

      await _markEmailVerifiedIfNeeded(user, studentId);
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

  /// Signs a limited admin in with their login code alone, from the same
  /// field a student uses. The code is the password; adminCodes/{code}
  /// only names the synthetic sign-in address, the same way a spent
  /// student code names the student account. A suspended admin is refused
  /// here and, independently, by every Firestore rule.
  Future<AppResult<AppUser>> _loginWithAdminCode(String code) async {
    DocumentSnapshot<Map<String, dynamic>> snapshot;
    try {
      snapshot = await _firestore.collection('adminCodes').doc(code).get();
    } on FirebaseException {
      return const AppError(
        AppFailure('تعذر التحقق من الكود. اتأكد من الإنترنت وحاول تاني.'),
      );
    }
    final loginEmail = snapshot.data()?['loginEmail'];
    if (loginEmail is! String || loginEmail.isEmpty) {
      return const AppError(AppFailure(codeNotFoundMessage));
    }
    User? user;
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: loginEmail,
        password: code,
      );
      user = credential.user;
    } on FirebaseAuthException catch (error) {
      return AppError(
        AppFailure(
          error.code == 'network-request-failed'
              ? 'تعذر الاتصال. اتأكد من الإنترنت وحاول تاني.'
              : codeNotFoundMessage,
        ),
      );
    }
    if (user == null) {
      return const AppError(AppFailure('تعذر التحقق من الحساب.'));
    }
    try {
      final profile = await _readProfile(user);
      // Suspended, or not a limited admin at all: the same generic
      // refusal a wrong code gets. Naming suspension here would confirm
      // to anyone typing codes that this one belongs to an admin.
      if (profile.role != UserRole.limitedAdmin ||
          profile.isSuspendedLimitedAdmin) {
        await _auth.signOut();
        return const AppError(AppFailure(codeNotFoundMessage));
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

  /// Records that the student's email proved itself. Firebase only sets
  /// emailVerified after the link mailed to that address is clicked, and the
  /// rules only accept this write when the token carries that proof, so the
  /// flag cannot be faked from a modified client. Best-effort: a failure here
  /// never blocks a sign-in that already succeeded.
  Future<void> _markEmailVerifiedIfNeeded(User user, String studentId) async {
    try {
      if (!user.emailVerified) return;
      // Email-registered students keep the flag with the address itself, in
      // private/contact (admin/owner + student only). Legacy code students
      // keep it on the student document, exactly as before.
      final contactRef = _firestore
          .collection('students')
          .doc(studentId)
          .collection('private')
          .doc('contact');
      final contact = (await contactRef.get()).data();
      if (contact != null) {
        if (contact['recoveryEmailVerified'] == true) return;
        if (contact['recoveryEmail'] != user.email) return;
        await contactRef.update({'recoveryEmailVerified': true});
        return;
      }
      final ref = _firestore.collection('students').doc(studentId);
      final data = (await ref.get()).data();
      if (data == null || data['recoveryEmailVerified'] == true) return;
      if (data['recoveryEmail'] != user.email) return;
      await ref.update({'recoveryEmailVerified': true});
    } on FirebaseException {
      // The next sign-in tries again.
    }
  }

  /// The message to show when the plan or the code no longer lets the student
  /// in, or null when it does.
  Future<String?> _planRefusal(String studentId) async {
    final snapshot = await _firestore
        .collection('students')
        .doc(studentId)
        .get();
    final data = snapshot.data();
    if (data == null) return 'تعذر العثور على حساب الطالب.';

    final now = DateTime.now();
    final endsAt = data['subscriptionEndsAt'];
    if (endsAt is Timestamp && !endsAt.toDate().isAfter(now)) {
      return 'اشتراكك خلص، كلم مدرسك يجددلك، وبعد التجديد ادخل بكودك الأصلي.';
    }
    final activationCode = data['activationCode'];
    if (activationCode is String && activationCode.isNotEmpty) {
      final code = await _firestore
          .collection('codes')
          .doc(activationCode)
          .get();
      final expiresAt = code.data()?['expiresAt'];
      if (expiresAt is Timestamp && !expiresAt.toDate().isAfter(now)) {
        return 'مدة الكود خلصت، كلم مدرسك يجددلك، وبعد التجديد ادخل بكودك الأصلي.';
      }
    }
    return null;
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
        _ => exception.message ?? 'تعذر إرسال رابط إعادة تعيين كلمة المرور.',
      };

  @override
  Future<void> logout() => _auth.signOut();

  Future<AppUser> _readProfile(User user) async {
    // Through the session cache: this read at sign-in is the one every
    // repository after it reuses instead of fetching the profile again.
    final data = await userProfileCache.profileFor(_firestore, user.uid);
    if (data.isEmpty) {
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
      status: data['status'] is String ? data['status'] as String : 'active',
    );
  }
}
