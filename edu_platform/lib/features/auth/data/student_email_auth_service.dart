import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/data/user_profile_cache.dart';
import '../../../core/device/device_binding.dart';
import '../../../shared/models/app_user.dart';
import 'google_account_picker.dart';

/// Version of the terms a student explicitly accepts at registration.
/// The rules require this exact field (with a server timestamp) on every
/// email registration, so consent cannot be skipped by a modified client.
const String studentTermsVersion = 'v1';

class StudentEmailAuthException implements Exception {
  const StudentEmailAuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

class StudentEmailRegistrationInput {
  const StudentEmailRegistrationInput({
    required this.name,
    required this.email,
    required this.password,
    required this.activationCode,
    required this.studentPhone,
    required this.parentPhone,
    required this.parentPhoneCountry,
    required this.grade,
    required this.termsAccepted,
  });

  final String name;
  final String email;
  final String password;
  final String activationCode;

  /// International form, e.g. +201012345678.
  final String studentPhone;
  final String parentPhone;
  final String parentPhoneCountry;
  final int grade;
  final bool termsAccepted;
}

/// What a Google sign-in attempt decided, so the login screen can route
/// without knowing Firebase error codes.
sealed class GoogleSignInOutcome {
  const GoogleSignInOutcome();
}

/// The account already belongs to a student: straight in, and the caller
/// applies the same one-teacher/chooser rule as every other sign-in.
class GoogleSignedIn extends GoogleSignInOutcome {
  const GoogleSignedIn(this.user);

  final AppUser user;
}

/// First time with this Google account: Firebase knows the student, the
/// platform does not yet. The session stays signed in while the student
/// completes the activation code, their data and the terms consent once.
class GoogleNeedsCompletion extends GoogleSignInOutcome {
  const GoogleNeedsCompletion({required this.email, this.displayName});

  final String email;
  final String? displayName;
}

/// The same email already registered with a password. Nothing is created
/// or lost: the student proves the password once and the Google account
/// is linked to the same student, subscription and teachers.
class GoogleAccountConflict extends GoogleSignInOutcome {
  const GoogleAccountConflict({required this.email, required this.credential});

  final String email;
  final AuthCredential credential;
}

/// First-time completion after Google sign-in: everything the email form
/// asks except the email and password, which Google already proved.
class StudentGoogleCompletionInput {
  const StudentGoogleCompletionInput({
    required this.name,
    required this.activationCode,
    required this.studentPhone,
    required this.parentPhone,
    required this.parentPhoneCountry,
    required this.grade,
    required this.termsAccepted,
  });

  final String name;
  final String activationCode;
  final String studentPhone;
  final String parentPhone;
  final String parentPhoneCountry;
  final int grade;
  final bool termsAccepted;
}

class TeacherChoice {
  const TeacherChoice({required this.teacherId, required this.label});

  final String teacherId;
  final String label;
}

enum TeacherEntryDecision { none, direct, choose }

/// One teacher: straight to the dashboard. More than one: the chooser page.
TeacherEntryDecision decideTeacherEntry(List<TeacherChoice> choices) {
  if (choices.isEmpty) return TeacherEntryDecision.none;
  if (choices.length == 1) return TeacherEntryDecision.direct;
  return TeacherEntryDecision.choose;
}

/// Turns a locally typed number into the international form the rules
/// accept: a leading trunk zero is dropped and the dial code is prepended.
String normalizePhone(String raw, String dialCode) {
  final compact = raw.replaceAll(RegExp(r'[\s\-()]'), '');
  if (compact.startsWith('+')) return compact;
  final local = compact.startsWith('0') ? compact.substring(1) : compact;
  return '$dialCode$local';
}

/// Returns an Arabic error message, or null when the input may be sent.
/// Consent is checked here for the UI and again in the Firestore rules,
/// which refuse an email registration without a consent timestamp.
String? validateStudentEmailRegistration(StudentEmailRegistrationInput input) {
  if (input.name.trim().isEmpty) return 'اكتب اسمك بالكامل.';
  final email = input.email.trim();
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
    return 'اكتب بريدًا إلكترونيًا صحيحًا (Gmail أو غيره).';
  }
  if (input.password.length < 8) {
    return 'كلمة السر لازم تكون 8 حروف أو أرقام على الأقل.';
  }
  if (input.activationCode.trim().length != 8) {
    return 'كود التفعيل 8 حروف وأرقام، راجعه من مدرسك.';
  }
  if (!RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(input.studentPhone)) {
    return 'اكتب رقم تليفونك بصورة صحيحة.';
  }
  if (!RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(input.parentPhone)) {
    return 'اكتب رقم ولي الأمر بصورة صحيحة.';
  }
  if (input.grade < 1 || input.grade > 12) return 'اختر الصف الدراسي.';
  if (!input.termsAccepted) {
    return 'لازم توافق على الشروط وسياسة الخصوصية قبل إتمام التسجيل.';
  }
  return null;
}

/// Email + password registration for students, beside the existing
/// code-only sign-in, which is untouched.
///
/// The activation code is spent exactly once, in the same transaction that
/// creates the student, the sign-in profile and the teacher enrollment, so
/// one code can never link two students (or two accounts) to a teacher.
/// The account stays signed out until the verification link mailed to the
/// student's address is clicked; daily sign-in is then email + password.
class StudentEmailAuthService {
  StudentEmailAuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  /// For widget tests that override the read-only helpers: no Firebase
  /// app exists there, and none is touched.
  StudentEmailAuthService.forTest();

  late final FirebaseAuth _auth;
  late final FirebaseFirestore _firestore;

  Future<void> register(StudentEmailRegistrationInput input) async {
    final error = validateStudentEmailRegistration(input);
    if (error != null) throw StudentEmailAuthException(error);

    final email = input.email.trim().toLowerCase();
    final code = input.activationCode.trim().toUpperCase();
    final checked = await _checkedCode(code, input.grade);

    final user = await _createOrResumeAccount(email, input.password);
    try {
      // Sent before the registration transaction: once the profile exists,
      // the auth stream signs an unverified email student straight back
      // out, and the verification mail must already be on its way by then.
      // A resumed attempt whose link was already clicked skips this.
      if (!user.emailVerified) await user.sendEmailVerification();
      await _completeRegistration(
        user: user,
        email: email,
        name: input.name,
        code: code,
        teacherId: checked.teacherId,
        codeData: checked.codeData,
        studentPhone: input.studentPhone,
        parentPhone: input.parentPhone,
        parentPhoneCountry: input.parentPhoneCountry,
        grade: input.grade,
      );
    } on FirebaseException {
      await _auth.signOut();
      throw const StudentEmailAuthException(
        'تعذر إتمام التسجيل. اتأكد من الكود والبيانات وحاول تاني، ولو الكود اتربط بحساب قبل كده كلم مدرسك.',
      );
    } on StudentEmailAuthException {
      await _auth.signOut();
      rethrow;
    }

    // The student proves the address is theirs before the first sign-in.
    await _auth.signOut();
  }

  /// Google sign-in for students, beside email + password and the legacy
  /// code. Google already proved the address, so there is no password and
  /// no verification link; a returning student goes straight in under the
  /// same device and plan checks as every other sign-in, and a first-time
  /// account stays signed in only to complete registration once.
  Future<GoogleSignInOutcome> signInWithGoogle(
    GoogleAccountChoice choice,
  ) async {
    final credential = GoogleAuthProvider.credential(idToken: choice.idToken);
    User user;
    try {
      final result = await _auth.signInWithCredential(credential);
      final signedIn = result.user;
      if (signedIn == null) {
        throw const StudentEmailAuthException('تعذر التأكد من حساب جوجل.');
      }
      user = signedIn;
    } on FirebaseAuthException catch (error) {
      // One account per email: this address registered with a password
      // first. Hand the pending credential back so the student can prove
      // the password once and link Google to the same account instead of
      // a duplicate student being created for the same email.
      if (error.code == 'account-exists-with-different-credential' &&
          error.credential != null) {
        return GoogleAccountConflict(
          email: error.email ?? choice.email,
          credential: error.credential!,
        );
      }
      throw StudentEmailAuthException(_authMessage(error));
    }
    return _googleOutcomeFor(user, choice);
  }

  /// Links the pending Google credential after the student proves the
  /// password of the account that already owns the email. The student,
  /// subscription and teacher links are the existing ones, untouched.
  Future<GoogleSignInOutcome> linkGoogleWithPassword({
    required String email,
    required String password,
    required AuthCredential credential,
  }) async {
    final user = await _signIn(email.trim().toLowerCase(), password);
    try {
      await user.linkWithCredential(credential);
    } on FirebaseAuthException catch (error) {
      if (error.code != 'credential-already-in-use' &&
          error.code != 'provider-already-linked') {
        throw StudentEmailAuthException(_authMessage(error));
      }
      // Already linked to this same account: signing in is enough.
    }
    return _googleOutcomeFor(
      user,
      GoogleAccountChoice(idToken: '', email: email),
    );
  }

  Future<GoogleSignInOutcome> _googleOutcomeFor(
    User user,
    GoogleAccountChoice choice,
  ) async {
    final profile = await _firestore.collection('users').doc(user.uid).get();
    final data = profile.data();
    if (data == null) {
      return GoogleNeedsCompletion(
        email: user.email ?? choice.email,
        displayName: user.displayName ?? choice.displayName,
      );
    }
    final role = userRoleFromString(data['role'] as String?);
    if (role != UserRole.student) {
      await _auth.signOut();
      throw const StudentEmailAuthException(
        'حساب جوجل ده مش مربوط بطالب. ادخل من بوابة المدرس بإيميلك وكلمة السر.',
      );
    }
    final studentId = data['studentId'];
    if (studentId is! String || studentId.isEmpty) {
      await _auth.signOut();
      throw const StudentEmailAuthException('تعذر العثور على حساب الطالب.');
    }
    // The same one-phone and running-plan checks as email/code sign-in:
    // Google is another door into the same account, not a way around them.
    final outcome = await DeviceBindingService(firestore: _firestore)
        .enforce(studentId: studentId, deviceId: await currentDeviceId());
    if (outcome == DeviceBindingOutcome.refused) {
      await _auth.signOut();
      throw const StudentEmailAuthException(deviceRefusedMessage);
    }
    final planError = await _planRefusal(studentId);
    if (planError != null) {
      await _auth.signOut();
      throw StudentEmailAuthException(planError);
    }
    userProfileCache.seed(user.uid, data);
    return GoogleSignedIn(
      AppUser(
        id: user.uid,
        name: data['name'] is String
            ? data['name'] as String
            : user.displayName ?? user.email ?? '',
        role: UserRole.student,
      ),
    );
  }

  /// Completes the one-time registration for a Google account that is
  /// already signed in. Same code, same consent, same private contact and
  /// same transaction as email registration; only the proof of the
  /// address differs, so the student stays signed in and goes straight
  /// to their dashboard or the teacher chooser.
  Future<AppUser> completeGoogleRegistration(
    StudentGoogleCompletionInput input,
  ) async {
    final user = _auth.currentUser;
    final email = user?.email?.trim().toLowerCase();
    if (user == null || email == null || email.isEmpty) {
      throw const StudentEmailAuthException(
        'ادخل بحساب جوجل الأول وبعدين كمل بياناتك.',
      );
    }
    final error = validateStudentEmailRegistration(
      StudentEmailRegistrationInput(
        name: input.name,
        email: email,
        // Google proved the address; there is no password to validate.
        password: 'google-account',
        activationCode: input.activationCode,
        studentPhone: input.studentPhone,
        parentPhone: input.parentPhone,
        parentPhoneCountry: input.parentPhoneCountry,
        grade: input.grade,
        termsAccepted: input.termsAccepted,
      ),
    );
    if (error != null) throw StudentEmailAuthException(error);

    final code = input.activationCode.trim().toUpperCase();
    final checked = await _checkedCode(code, input.grade);
    try {
      final studentId = await _completeRegistration(
        user: user,
        email: email,
        name: input.name,
        code: code,
        teacherId: checked.teacherId,
        codeData: checked.codeData,
        studentPhone: input.studentPhone,
        parentPhone: input.parentPhone,
        parentPhoneCountry: input.parentPhoneCountry,
        grade: input.grade,
      );
      // The auth stream may have cached the missing profile while the
      // student was completing the form; seed the real one so routing
      // and every repository see the student immediately.
      userProfileCache.seed(user.uid, {
        'role': 'student',
        'name': input.name.trim(),
        'studentId': studentId,
      });
      return AppUser(
        id: user.uid,
        name: input.name.trim(),
        role: UserRole.student,
      );
    } on FirebaseException {
      throw const StudentEmailAuthException(
        'تعذر إتمام التسجيل. اتأكد من الكود والبيانات وحاول تاني، ولو الكود اتربط بحساب قبل كده كلم مدرسك.',
      );
    }
  }

  /// Refuses a spent, unknown or wrong-grade code before any account or
  /// registration write happens, whichever door the student came through.
  Future<({String teacherId, Map<String, dynamic> codeData})> _checkedCode(
    String code,
    int grade,
  ) async {
    final codeData = (await _readCode(code)).data();
    if (codeData == null) {
      throw const StudentEmailAuthException(
        'الكود ده مش موجود. راجع الكود، ولو مش متأكد كلم مدرسك.',
      );
    }
    if (codeData['isUsed'] == true) {
      throw const StudentEmailAuthException(
        'الكود ده اتستخدم قبل كده واتربط بحساب طالب. لو ده حسابك ادخل بإيميلك وكلمة السر، ولو لا كلم مدرسك.',
      );
    }
    final teacherId = codeData['teacherId'];
    if (teacherId is! String || teacherId.isEmpty) {
      throw const StudentEmailAuthException('الكود ده مش مربوط بمدرس.');
    }
    final allowedGrades = codeData['allowedGrades'];
    if (allowedGrades is List && !allowedGrades.contains(grade)) {
      throw const StudentEmailAuthException(
        'الكود ده مش للصف اللي اخترته. راجع مدرسك.',
      );
    }
    return (teacherId: teacherId, codeData: codeData);
  }

  /// The all-or-nothing registration transaction shared by email and
  /// Google: student, private contact, profile, enrollment and the spent
  /// code land together or not at all, so one code can never link two
  /// students and the email/phone privacy split cannot be skipped.
  Future<String> _completeRegistration({
    required User user,
    required String email,
    required String name,
    required String code,
    required String teacherId,
    required Map<String, dynamic> codeData,
    required String studentPhone,
    required String parentPhone,
    required String parentPhoneCountry,
    required int grade,
  }) async {
    final existingProfile = await _firestore
        .collection('users')
        .doc(user.uid)
        .get();
    if (existingProfile.exists) {
      throw const StudentEmailAuthException(
        'الإيميل ده مسجل قبل كده. ادخل بإيميلك وكلمة السر أو بحساب جوجل.',
      );
    }

    final studentId = _firestore.collection('students').doc().id;
    final deviceId = await currentDeviceId();
    final subscriptionEndsAt = _subscriptionEnd(codeData);

    await _firestore.runTransaction((tx) async {
      final codeRef = _firestore.collection('codes').doc(code);
      final freshCode = (await tx.get(codeRef)).data();
      if (freshCode == null || freshCode['isUsed'] == true) {
        throw const StudentEmailAuthException(
          'الكود ده اتستخدم قبل كده واتربط بحساب طالب تاني.',
        );
      }
      tx.set(_firestore.collection('students').doc(studentId), {
        'studentId': studentId,
        'authUid': user.uid,
        'name': name.trim(),
        'teacherId': teacherId,
        'grade': grade,
        'parentPhone': parentPhone,
        'parentPhoneCountry': parentPhoneCountry,
        // Email and the student's own phone are NOT on this document:
        // the current teacher reads it for the parent WhatsApp report
        // (parentPhone above), and the owner's rule is that the teacher
        // sees the parent number only. They live in private/contact
        // below, readable by the admin/owner and the student alone.
        'termsAcceptedAt': FieldValue.serverTimestamp(),
        'termsVersion': studentTermsVersion,
        'subscriptionEndsAt': ?subscriptionEndsAt,
        'status': 'active',
        'deviceId': deviceId,
        'activationCode': code,
        'createdAt': FieldValue.serverTimestamp(),
        'totalScore': 0,
      });
      tx.set(
        _firestore
            .collection('students')
            .doc(studentId)
            .collection('private')
            .doc('contact'),
        {
          'studentId': studentId,
          'authUid': user.uid,
          'email': email,
          'studentPhone': studentPhone,
          'recoveryEmail': email,
          'recoveryEmailVerified': false,
          'createdAt': FieldValue.serverTimestamp(),
        },
      );
      tx.set(_firestore.collection('users').doc(user.uid), {
        'role': 'student',
        'name': name.trim(),
        'studentId': studentId,
        'createdAt': FieldValue.serverTimestamp(),
      });
      tx.set(
        _firestore
            .collection('studentEnrollments')
            .doc('${user.uid}_$teacherId'),
        {
          'authUid': user.uid,
          'studentId': studentId,
          'teacherId': teacherId,
          'activationCode': code,
          // Snapshot of the teacher's name as stamped on the code at
          // generation, so the chooser can name the teacher without the
          // student reading teachers/{id}. The rules require an exact
          // copy when the code carries one, and none when it does not.
          if (freshCode['teacherName'] is String)
            'teacherName': freshCode['teacherName'],
          'createdAt': FieldValue.serverTimestamp(),
        },
      );
      // No loginEmail stamp: the teacher reads their own codes, and the
      // student's email is admin/owner-only (private/contact above).
      tx.update(codeRef, {
        'isUsed': true,
        'studentId': studentId,
        'usedAt': FieldValue.serverTimestamp(),
      });
    });
    return studentId;
  }

  /// The message to show when the plan or the code no longer lets the
  /// student in, or null when it does. Mirrors the email/code sign-in
  /// check so Google cannot bypass an expired subscription.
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

  /// Mails the verification link again for an account that registered but
  /// never clicked it. Password recovery stays on the existing
  /// forgot-password screen.
  Future<void> resendVerificationEmail(String email, String password) async {
    final user = await _signIn(email.trim().toLowerCase(), password);
    try {
      if (user.emailVerified) {
        throw const StudentEmailAuthException(
          'إيميلك متفعل بالفعل، ادخل على طول.',
        );
      }
      await user.sendEmailVerification();
    } finally {
      await _auth.signOut();
    }
  }

  /// Every teacher this student is linked to, oldest code first, labelled
  /// by the teacher-name snapshot stored on the enrollment when the code
  /// was spent. Students never read teachers/{id}: the name travels on
  /// the code (stamped at generation) and is copied onto the enrollment.
  /// Codes minted before snapshots existed have no name to copy, so those
  /// choices fall back to a plain label rather than the code itself.
  ///
  /// The teacher of the student's original code is merged in when they
  /// have no enrollment document (registered before enrollments existed),
  /// so a legacy student who added a second teacher can switch back.
  Future<List<TeacherChoice>> teacherChoices() async {
    final user = _auth.currentUser;
    if (user == null) return const [];
    final studentId = await _studentIdFor(user.uid);
    final enrollments = await _firestore
        .collection('studentEnrollments')
        .where('authUid', isEqualTo: user.uid)
        .get();
    final docs = [...enrollments.docs]
      ..sort((a, b) {
        final aAt = a.data()['createdAt'];
        final bAt = b.data()['createdAt'];
        if (aAt is Timestamp && bAt is Timestamp) return aAt.compareTo(bAt);
        return 0;
      });
    final choices = [
      for (final doc in docs)
        TeacherChoice(
          teacherId: doc.data()['teacherId'] as String,
          label: _snapshotLabel(doc.data()['teacherName']),
        ),
    ];

    final student = await _firestore
        .collection('students')
        .doc(studentId)
        .get();
    final activationCode = student.data()?['activationCode'];
    if (activationCode is String && activationCode.isNotEmpty) {
      try {
        final code = await _firestore
            .collection('codes')
            .doc(activationCode)
            .get();
        final originalTeacherId = code.data()?['teacherId'];
        if (originalTeacherId is String &&
            originalTeacherId.isNotEmpty &&
            choices.every((choice) => choice.teacherId != originalTeacherId)) {
          choices.insert(
            0,
            TeacherChoice(
              teacherId: originalTeacherId,
              label: _snapshotLabel(code.data()?['teacherName']),
            ),
          );
        }
      } on FirebaseException {
        // The enrollment choices above still stand on their own.
      }
    }
    if (choices.isNotEmpty) return choices;

    final teacherId = student.data()?['teacherId'];
    if (teacherId is String && teacherId.isNotEmpty) {
      return [TeacherChoice(teacherId: teacherId, label: 'مدرسك')];
    }
    return const [];
  }

  String _snapshotLabel(Object? teacherName) =>
      teacherName is String && teacherName.trim().isNotEmpty
      ? teacherName
      : 'مدرسك';

  /// Makes [teacherId] the active teacher. The rules only allow a teacher
  /// the student holds an enrollment (a spent code) for.
  Future<void> switchTeacher(String teacherId) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const StudentEmailAuthException('ادخل الأول وبعدين اختر مدرسك.');
    }
    final studentId = await _studentIdFor(user.uid);
    final student = await _firestore
        .collection('students')
        .doc(studentId)
        .get();
    if (student.data()?['teacherId'] == teacherId) return;
    await _firestore.collection('students').doc(studentId).update({
      'teacherId': teacherId,
    });
  }

  /// Links the signed-in student to another teacher with a fresh code.
  /// The code is spent in the same transaction as the enrollment, so it
  /// cannot link a second student afterwards.
  Future<void> redeemAdditionalTeacherCode(String rawCode) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const StudentEmailAuthException('ادخل الأول وبعدين ضيف الكود.');
    }
    final code = rawCode.trim().toUpperCase();
    if (code.length != 8) {
      throw const StudentEmailAuthException(
        'كود التفعيل 8 حروف وأرقام، راجعه من مدرسك.',
      );
    }
    final studentId = await _studentIdFor(user.uid);
    final codeData = (await _readCode(code)).data();
    if (codeData == null) {
      throw const StudentEmailAuthException(
        'الكود ده مش موجود. راجع الكود، ولو مش متأكد كلم مدرسك.',
      );
    }
    if (codeData['isUsed'] == true) {
      throw const StudentEmailAuthException(
        'الكود ده اتستخدم قبل كده واتربط بحساب طالب. كلم مدرسك يديك كود جديد.',
      );
    }
    final now = DateTime.now();
    final expiresAt = codeData['expiresAt'];
    final activationExpiresAt = codeData['activationExpiresAt'];
    if ((expiresAt is Timestamp && !expiresAt.toDate().isAfter(now)) ||
        (activationExpiresAt is Timestamp &&
            !activationExpiresAt.toDate().isAfter(now))) {
      throw const StudentEmailAuthException(
        'الكود ده منتهي. كلم مدرسك يديك كود جديد.',
      );
    }
    final teacherId = codeData['teacherId'];
    if (teacherId is! String || teacherId.isEmpty) {
      throw const StudentEmailAuthException('الكود ده مش مربوط بمدرس.');
    }
    final existingEnrollment = await _firestore
        .collection('studentEnrollments')
        .doc('${user.uid}_$teacherId')
        .get();
    if (existingEnrollment.exists) {
      throw const StudentEmailAuthException(
        'انت مربوط بالمدرس ده بالفعل، اختره من شاشة اختيار المدرس.',
      );
    }
    final student = await _firestore
        .collection('students')
        .doc(studentId)
        .get();
    final allowedGrades = codeData['allowedGrades'];
    final grade = student.data()?['grade'];
    if (allowedGrades is List &&
        grade is int &&
        !allowedGrades.contains(grade)) {
      throw const StudentEmailAuthException(
        'الكود ده مش للصف بتاعك. راجع مدرسك.',
      );
    }
    try {
      await _firestore.runTransaction((tx) async {
        final codeRef = _firestore.collection('codes').doc(code);
        final freshCode = (await tx.get(codeRef)).data();
        if (freshCode == null || freshCode['isUsed'] == true) {
          throw const StudentEmailAuthException(
            'الكود ده اتستخدم قبل كده واتربط بحساب طالب تاني.',
          );
        }
        tx.set(
          _firestore
              .collection('studentEnrollments')
              .doc('${user.uid}_$teacherId'),
          {
            'authUid': user.uid,
            'studentId': studentId,
            'teacherId': teacherId,
            'activationCode': code,
            if (freshCode['teacherName'] is String)
              'teacherName': freshCode['teacherName'],
            'createdAt': FieldValue.serverTimestamp(),
          },
        );
        // No loginEmail stamp: the teacher reads their own codes, and the
        // student's email is admin/owner-only.
        tx.update(codeRef, {
          'isUsed': true,
          'studentId': studentId,
          'usedAt': FieldValue.serverTimestamp(),
        });
      });
    } on FirebaseException {
      throw const StudentEmailAuthException(
        'تعذر ربط الكود. اتأكد منه وحاول تاني.',
      );
    }
  }

  Future<DocumentSnapshot<Map<String, dynamic>>> _readCode(String code) async {
    try {
      return await _firestore.collection('codes').doc(code).get();
    } on FirebaseException {
      throw const StudentEmailAuthException(
        'تعذر التحقق من الكود. اتأكد من الإنترنت وحاول تاني.',
      );
    }
  }

  Future<User> _createOrResumeAccount(String email, String password) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw const StudentEmailAuthException('تعذر إنشاء الحساب.');
      }
      return user;
    } on FirebaseAuthException catch (error) {
      // A previous attempt created the account but did not finish the
      // registration transaction: signing in with the same password resumes
      // it instead of locking the student out of their own address.
      if (error.code == 'email-already-in-use') {
        return _signIn(email, password);
      }
      throw StudentEmailAuthException(_authMessage(error));
    }
  }

  Future<User> _signIn(String email, String password) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw const StudentEmailAuthException('تعذر التحقق من الحساب.');
      }
      return user;
    } on FirebaseAuthException catch (error) {
      throw StudentEmailAuthException(_authMessage(error));
    }
  }

  String _authMessage(FirebaseAuthException error) => switch (error.code) {
    'invalid-email' => 'البريد الإلكتروني غير صالح.',
    'weak-password' => 'كلمة السر ضعيفة، اختر كلمة أطول.',
    'wrong-password' || 'invalid-credential' => 'الإيميل ده مسجل بكلمة سر مختلفة. ادخل بيها أو استرجعها من «نسيت كلمة السر».',
    'too-many-requests' =>
      'محاولات كثيرة في وقت قصير. انتظر قليلًا ثم أعد المحاولة.',
    'network-request-failed' => 'تعذر الاتصال. اتأكد من الإنترنت وحاول تاني.',
    _ => 'تعذر إتمام العملية. حاول تاني.',
  };

  Future<String> _studentIdFor(String uid) async {
    final profile = await _firestore.collection('users').doc(uid).get();
    final studentId = profile.data()?['studentId'];
    if (studentId is! String || studentId.isEmpty) {
      throw const StudentEmailAuthException('تعذر العثور على حساب الطالب.');
    }
    return studentId;
  }

  /// The plan ends with the package the code was sold with, and never past
  /// the code's own outer expiry.
  Timestamp? _subscriptionEnd(Map<String, dynamic> codeData) {
    final expiresAt = codeData['expiresAt'];
    final durationDays = codeData['durationDays'];
    if (durationDays is int && durationDays > 0) {
      final byPackage = DateTime.now().add(Duration(days: durationDays));
      if (expiresAt is Timestamp && expiresAt.toDate().isBefore(byPackage)) {
        return expiresAt;
      }
      return Timestamp.fromDate(byPackage);
    }
    return expiresAt is Timestamp ? expiresAt : null;
  }
}
