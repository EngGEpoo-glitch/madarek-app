import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../../../core/data/user_profile_cache.dart';
import '../../../../core/device/device_identity.dart';
import '../../../../core/error/failures.dart';
import '../../../../shared/models/student_account.dart';
import '../../domain/models/student_profile.dart';
import '../../domain/repositories/student_repository.dart';

/// Enough of an address to reach a person: one @, something either side, and a
/// dot in the domain. The app never sends mail here; an administrator uses it to
/// find the account, so a typo would only surface then.
bool _looksLikeEmail(String value) {
  final at = value.indexOf('@');
  if (at <= 0 || at == value.length - 1) return false;
  if (value.indexOf('@', at + 1) != -1) return false;
  final domain = value.substring(at + 1);
  return domain.contains('.') &&
      !domain.startsWith('.') &&
      !domain.endsWith('.') &&
      !value.contains(' ');
}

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
      return grades.isEmpty
          ? List<int>.generate(12, (index) => index + 1)
          : grades;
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
    if (normalizedCode.length < 6 ||
        normalizedName.isEmpty ||
        normalizedPhone.isEmpty ||
        !_looksLikeEmail(normalizedEmail) ||
        grade < 1 ||
        grade > 12) {
      throw const AppFailure('أكمل بيانات التسجيل بصورة صحيحة.');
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
        // The plan runs for as long as the package the code belongs to.
        final packageSnapshot = await transaction.get(
          registrationFirestore
              .collection('packages')
              .doc(codeData['packageId'] as String? ?? ''),
        );
        final durationDays =
            (packageSnapshot.data()?['durationDays'] as num?)?.toInt() ?? 0;
        if (durationDays < 1) {
          throw const AppFailure('الباقة المرتبطة بالكود غير صالحة.');
        }
        final subscriptionEndsAt = DateTime.now().add(
          Duration(days: durationDays),
        );

        transaction
          ..set(studentRef, {
            'studentId': studentId,
            'authUid': createdUser!.uid,
            'name': normalizedName,
            'teacherId': codeData['teacherId'],
            'grade': grade,
            'parentPhone': normalizedPhone,
            'recoveryEmail': normalizedEmail,
            'subscriptionEndsAt': Timestamp.fromDate(subscriptionEndsAt),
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

        transaction
          ..update(studentRef, {
            'subscriptionEndsAt': Timestamp.fromDate(nextExpiry),
            'lastRenewalCode': normalizedCode,
          })
          ..update(codeRef, {
            'isUsed': true,
            'studentId': studentId,
            'usedAt': FieldValue.serverTimestamp(),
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
      return 'كود التفعيل مستخدم بالفعل أو غير صالح. '
          'اطلب كودًا جديدًا من مدرسك وحاول مرة أخرى.';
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
