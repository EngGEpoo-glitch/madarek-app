import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../../../core/data/user_profile_cache.dart';
import '../../../../core/device/device_identity.dart';
import '../../../../core/error/failures.dart';
import '../../../../shared/models/student_account.dart';
import '../../domain/models/student_profile.dart';
import '../../domain/registration_validation.dart';
import '../../domain/repositories/student_repository.dart';

class FirestoreStudentRepository implements StudentRepository {
  FirestoreStudentRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  Future<List<int>> getAllowedGradesForCode(String code) async {
    try {
      final normalizedCode = code.trim().toUpperCase();
      final snapshot = await _firestore
          .collection('codes')
          .doc(normalizedCode)
          .get();
      final data = snapshot.data();
      if (data == null) {
        throw const AppFailure('كود التفعيل غير صحيح.');
      }
      if (data['isUsed'] != false) {
        throw const AppFailure('كود التفعيل مستخدم بالفعل.');
      }
      final expiresAt = data['expiresAt'];
      if (expiresAt is! Timestamp ||
          !expiresAt.toDate().isAfter(DateTime.now())) {
        throw const AppFailure('انتهت صلاحية كود التفعيل.');
      }

      final grades =
          (data['allowedGrades'] as List<dynamic>? ?? [])
              .whereType<num>()
              .map((grade) => grade.toInt())
              .where((grade) => grade >= 1 && grade <= 12)
              .toSet()
              .toList()
            ..sort();
      // A code with no grades can never be accepted: the rules require the
      // student's grade to be one of the code's own. Offering all twelve would
      // guarantee a refusal that looks like the code's fault.
      if (grades.isEmpty) {
        throw const AppFailure(
          'الكود ده مش مربوط بأي صف. كلم مدرسك يعملك كود جديد.',
        );
      }
      return grades;
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر التحقق من كود التفعيل.');
    }
  }

  @override
  Future<String> register({
    required String code,
    required String name,
    required String parentPhone,
    required String recoveryEmail,
    required int grade,
  }) async {
    final normalizedCode = code.trim().toUpperCase();
    final normalizedName = name.trim();
    final normalizedPhone = parentPhone.trim();
    final normalizedEmail = recoveryEmail.trim().toLowerCase();
    // The same bounds the rules enforce, checked here so the student reads the
    // real reason instead of a flat refusal. The code's own grades are read
    // below, inside the transaction, and checked again there.
    final inputError = registrationInputError(
      code: normalizedCode,
      name: normalizedName,
      parentPhone: normalizedPhone,
      recoveryEmail: normalizedEmail,
      grade: grade,
      allowedGrades: const <int>[],
    );
    if (inputError != null && !inputError.contains('مش مربوط')) {
      throw AppFailure(inputError);
    }

    // The phone that registers the code is the phone the code belongs to.
    final deviceId = await DeviceIdentity.current();
    if (deviceId.length < 12) {
      throw const AppFailure('تعذر التعرف على الجهاز. أعد فتح التطبيق.');
    }

    FirebaseApp? secondaryApp;
    User? createdUser;
    var registrationCommitted = false;
    try {
      final studentId = _firestore.collection('students').doc().id;
      final email = studentAuthEmail(studentId);
      secondaryApp = await Firebase.initializeApp(
        name: 'student-registration-${DateTime.now().microsecondsSinceEpoch}',
        options: Firebase.app().options,
      );
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      final credential = await secondaryAuth.createUserWithEmailAndPassword(
        email: email,
        password: normalizedCode,
      );
      createdUser = credential.user;
      if (createdUser == null) {
        throw const AppFailure('تعذر إنشاء حساب الطالب.');
      }

      final registrationFirestore = FirebaseFirestore.instanceFor(
        app: secondaryApp,
      );
      final studentRef = registrationFirestore
          .collection('students')
          .doc(studentId);
      final userRef = registrationFirestore
          .collection('users')
          .doc(createdUser.uid);
      final codeRef = registrationFirestore
          .collection('codes')
          .doc(normalizedCode);

      await registrationFirestore.runTransaction((transaction) async {
        final codeSnapshot = await transaction.get(codeRef);
        final codeData = codeSnapshot.data();
        if (codeData == null) {
          throw const AppFailure('كود التفعيل غير صحيح.');
        }
        if (codeData['isUsed'] != false) {
          throw const AppFailure('كود التفعيل مستخدم بالفعل.');
        }
        final expiresAt = codeData['expiresAt'];
        if (expiresAt is! Timestamp ||
            !expiresAt.toDate().isAfter(DateTime.now())) {
          throw const AppFailure('انتهت صلاحية كود التفعيل.');
        }
        // The plan runs to the end the code itself carries. That date was
        // written by the server when the code was generated, so a phone whose
        // clock is wrong cannot move the plan, and the value can never land
        // past the length the rules allow for the package.
        final subscriptionEndsAt = expiresAt;

        // The rules accept a registration only when the grade is one of the
        // code's own grades. Say which grades the code covers instead of
        // letting the write come back refused.
        final codeGrades = (codeData['allowedGrades'] as List<dynamic>? ?? [])
            .whereType<num>()
            .map((value) => value.toInt())
            .toList(growable: false);
        final gradeError = registrationInputError(
          code: normalizedCode,
          name: normalizedName,
          parentPhone: normalizedPhone,
          recoveryEmail: normalizedEmail,
          grade: grade,
          allowedGrades: codeGrades,
        );
        if (gradeError != null) {
          throw AppFailure(gradeError);
        }

        transaction
          ..set(studentRef, {
            'studentId': studentId,
            'authUid': createdUser!.uid,
            'name': normalizedName,
            'teacherId': codeData['teacherId'],
            'grade': grade,
            'parentPhone': normalizedPhone,
            'recoveryEmail': normalizedEmail,
            'subscriptionEndsAt': subscriptionEndsAt,
            'status': 'active',
            'deviceId': deviceId,
            'activationCode': normalizedCode,
            'createdAt': FieldValue.serverTimestamp(),
            'totalScore': 0,
          })
          ..set(userRef, {
            'role': 'student',
            'name': normalizedName,
            'studentId': studentId,
            'createdAt': FieldValue.serverTimestamp(),
          })
          ..update(codeRef, {
            'isUsed': true,
            'studentId': studentId,
            'usedAt': FieldValue.serverTimestamp(),
          });
      });
      registrationCommitted = true;

      try {
        await _auth.signInWithEmailAndPassword(
          email: email,
          password: normalizedCode,
        );
      } on FirebaseAuthException {
        throw AppFailure(
          'تم إنشاء الحساب. رقم الطالب $studentId؛ سجّل الدخول بهذا الرقم وكود التفعيل.',
        );
      }
      return studentId;
    } on FirebaseAuthException catch (error) {
      throw AppFailure(_authErrorMessage(error));
    } on FirebaseException catch (error) {
      if (createdUser != null && !registrationCommitted) {
        await _deleteUncommittedAuthUser(createdUser);
      }
      throw AppFailure(_registrationErrorMessage(error));
    } on AppFailure {
      if (createdUser != null && !registrationCommitted) {
        await _deleteUncommittedAuthUser(createdUser);
      }
      rethrow;
    } finally {
      await secondaryApp?.delete();
    }
  }

  @override
  Future<StudentProfile> getCurrentStudent() async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) {
      throw const AppFailure('سجّل الدخول لعرض بيانات الطالب.');
    }

    try {
      final userSnapshot = await _firestore
          .collection('users')
          .doc(currentUser.uid)
          .get();
      final studentId = userSnapshot.data()?['studentId'];
      if (studentId is! String || studentId.isEmpty) {
        throw const AppFailure('تعذر العثور على حساب الطالب.');
      }

      final studentSnapshot = await _firestore
          .collection('students')
          .doc(studentId)
          .get();
      final data = studentSnapshot.data();
      if (data == null) {
        throw const AppFailure('لم يتم العثور على بيانات الطالب.');
      }
      if (data['status'] != 'active') {
        throw const AppFailure('حساب الطالب غير نشط حاليًا.');
      }

      return StudentProfile(
        id: studentId,
        name: data['name'] as String? ?? '',
        teacherId: data['teacherId'] as String? ?? '',
        grade: (data['grade'] as num?)?.toInt() ?? 0,
        parentPhone: data['parentPhone'] as String? ?? '',
        subscriptionEndsAt: (data['subscriptionEndsAt'] as Timestamp?)
            ?.toDate(),
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل بيانات الطالب.');
    }
  }

  @override
  Future<DateTime> renewPlan({required String code}) async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');
    final normalizedCode = code.trim().toUpperCase();
    if (normalizedCode.length < 6) {
      throw const AppFailure('كود التجديد غير صحيح.');
    }
    try {
      final userData = await userProfileCache.profileFor(_firestore, user.uid);
      final studentId = userData['studentId'];
      if (userData['role'] != 'student' ||
          studentId is! String ||
          studentId.isEmpty) {
        throw const AppFailure('تجديد الباقة متاح لحساب الطالب فقط.');
      }
      final studentRef = _firestore.collection('students').doc(studentId);
      final codeRef = _firestore.collection('codes').doc(normalizedCode);

      return await _firestore.runTransaction<Timestamp>((transaction) async {
        final codeSnapshot = await transaction.get(codeRef);
        final codeData = codeSnapshot.data();
        if (codeData == null) {
          throw const AppFailure('كود التجديد غير صحيح.');
        }
        if (codeData['isUsed'] != false) {
          throw const AppFailure('الكود ده مستخدم بالفعل.');
        }
        final codeExpiry = codeData['expiresAt'];
        if (codeExpiry is! Timestamp ||
            !codeExpiry.toDate().isAfter(DateTime.now())) {
          throw const AppFailure('انتهت صلاحية الكود.');
        }
        final packageSnapshot = await transaction.get(
          _firestore
              .collection('packages')
              .doc(codeData['packageId'] as String? ?? ''),
        );
        final durationDays =
            (packageSnapshot.data()?['durationDays'] as num?)?.toInt() ?? 0;
        if (durationDays < 1) {
          throw const AppFailure('الباقة المرتبطة بالكود غير صالحة.');
        }
        final studentSnapshot = await transaction.get(studentRef);
        final currentExpiry = studentSnapshot.data()?['subscriptionEndsAt'];
        final now = DateTime.now();
        final from = currentExpiry is Timestamp &&
                currentExpiry.toDate().isAfter(now)
            ? currentExpiry.toDate()
            : now;
        final nextExpiry = from.add(Duration(days: durationDays));

        // The renewal code also records the code the account was created with.
        // That code is the account's password, and this document is the only
        // one the app may read before signing in, so it is what lets a student
        // sign back in with either code.
        final activationCode = studentSnapshot.data()?['activationCode'];
        transaction
          ..update(studentRef, {
            'subscriptionEndsAt': Timestamp.fromDate(nextExpiry),
            'lastRenewalCode': normalizedCode,
          })
          ..update(codeRef, {
            'isUsed': true,
            'studentId': studentId,
            'usedAt': FieldValue.serverTimestamp(),
            'studentActivationCode': activationCode is String
                ? activationCode
                : '',
          });
        return Timestamp.fromDate(nextExpiry);
      }).then((value) => value.toDate());
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تجديد الباقة.');
    }
  }

  /// A refusal from the rules while registering has one likely cause once the
  /// code is spent inside the registration itself: another registration took
  /// the code between the check and the write. The raw refusal reads
  /// "Missing or insufficient permissions", which tells a student nothing.
  String _registrationErrorMessage(FirebaseException error) {
    if (error.code == 'permission-denied') {
      // The server refused one of the writes. It is almost never the code: the
      // code was read and checked a moment ago. Say what to check instead of
      // blaming the code, which sent people back to their teacher for nothing.
      return 'الخادم رفض التسجيل. راجع رقم ولي الأمر والإيميل والصف، '
          'ولو المشكلة فضلت كلم مدرسك.';
    }
    return error.message ?? 'تعذر إكمال تسجيل الطالب.';
  }

  Future<void> _deleteUncommittedAuthUser(User user) async {
    try {
      await user.delete();
    } on FirebaseAuthException catch (error) {
      throw AppFailure(
        'تعذر إكمال التسجيل (${error.message ?? error.code})، '
        'كما تعذر تنظيف حساب الدخول المؤقت (${error.code}).',
      );
    }
  }

  String _authErrorMessage(FirebaseAuthException error) {
    return switch (error.code) {
      'email-already-in-use' => 'هذا الكود مرتبط بحساب مسجل مسبقًا.',
      'invalid-email' => 'تعذر إنشاء بريد الطالب الاصطناعي.',
      'weak-password' => 'كود التفعيل لا يصلح ككلمة مرور؛ تواصل مع المدرس.',
      'operation-not-allowed' => 'فعّل تسجيل الدخول بالبريد وكلمة المرور في إعدادات Firebase Authentication.',
      _ => error.message ?? 'تعذر إنشاء حساب الطالب.',
    };
  }
}
