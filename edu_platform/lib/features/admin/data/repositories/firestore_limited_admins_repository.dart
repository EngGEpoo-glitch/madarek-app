import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../../../core/error/failures.dart';
import '../../domain/models/limited_admin.dart';
import '../../domain/renewal_month.dart';
import '../../domain/repositories/limited_admins_repository.dart';

/// The alphabet a limited admin's login code is drawn from: the same one
/// student codes use, so the same 8-character field accepts both and the
/// two code spaces share one shape the rules can pin.
const limitedAdminCodeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

bool isValidLimitedAdminCode(String code) =>
    code.length == 8 && code.split('').every(limitedAdminCodeAlphabet.contains);

String generateLimitedAdminCode([Random? random]) {
  final rng = random ?? Random.secure();
  return List.generate(
    8,
    (_) =>
        limitedAdminCodeAlphabet[rng.nextInt(limitedAdminCodeAlphabet.length)],
  ).join();
}

/// Firestore implementation of limited-admin accounts and renewal by code.
///
/// Data model, chosen for the smallest change that keeps the owner whole:
/// `users/{uid}` with role `limitedAdmin` and status `active`/`suspended`
/// (the owner's existing `admin` role is untouched, so every existing
/// owner rule arm stays owner-only), plus `adminCodes/{code}` naming the
/// synthetic sign-in address, exactly mirroring how a spent student code
/// names the student account. The code is the Firebase password and is
/// stored nowhere readable.
class FirestoreLimitedAdminsRepository implements LimitedAdminsRepository {
  FirestoreLimitedAdminsRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  @override
  Future<List<LimitedAdminProfile>> getLimitedAdmins() async {
    try {
      final snapshot = await _firestore
          .collection('users')
          .where('role', isEqualTo: 'limitedAdmin')
          .get();
      final admins =
          snapshot.docs
              .map(
                (document) => LimitedAdminProfile(
                  id: document.id,
                  name: document.data()['name'] as String? ?? '',
                  isActive: document.data()['status'] == 'active',
                ),
              )
              .toList()
            ..sort((a, b) => a.name.compareTo(b.name));
      return admins;
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل الأدمن المحدودين.');
    }
  }

  @override
  Future<LimitedAdminProfile> createLimitedAdmin({
    required String name,
    required String code,
  }) async {
    final trimmedName = name.trim();
    final normalizedCode = code.trim().toUpperCase();
    if (trimmedName.isEmpty) {
      throw const AppFailure('اكتب اسم الأدمن الأول.');
    }
    if (!isValidLimitedAdminCode(normalizedCode)) {
      throw const AppFailure(
        'كود الدخول لازم يكون 8 حروف وأرقام من حروف الأكواد المعتادة، من غير 0 و1 وحرفي I وO.',
      );
    }
    try {
      // The two code spaces must never collide: a code that is also a
      // student code would sign the wrong person in. The rules refuse the
      // collision too; checking here gives the owner a plain message.
      final studentCode = await _firestore
          .collection('codes')
          .doc(normalizedCode)
          .get();
      if (studentCode.exists) {
        throw const AppFailure('الكود ده مستخدم ككود طالب، اختر كود تاني.');
      }
      final existingAdminCode = await _firestore
          .collection('adminCodes')
          .doc(normalizedCode)
          .get();
      if (existingAdminCode.exists) {
        throw const AppFailure('الكود ده مستخدم لأدمن تاني، اختر كود تاني.');
      }
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر التحقق من الكود.');
    }

    // The sign-in address is synthetic and random, like a student's: the
    // admin holds only the code, and adminCodes/{code} is how the login
    // screen finds this address from the code alone.
    final loginEmail =
        'limited_${_firestore.collection('users').doc().id}@madarek.com';
    FirebaseApp? secondaryApp;
    User? createdAuthUser;
    try {
      secondaryApp = await Firebase.initializeApp(
        name: 'limited-admin-${DateTime.now().microsecondsSinceEpoch}',
        options: Firebase.app().options,
      );
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      final credential = await secondaryAuth.createUserWithEmailAndPassword(
        email: loginEmail,
        password: normalizedCode,
      );
      createdAuthUser = credential.user;
      if (createdAuthUser == null) {
        throw const AppFailure('تعذر إنشاء حساب دخول الأدمن.');
      }
      final uid = createdAuthUser.uid;
      final batch = _firestore.batch()
        ..set(_firestore.collection('users').doc(uid), {
          'role': 'limitedAdmin',
          'name': trimmedName,
          'status': 'active',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'createdBy': _auth.currentUser?.uid,
        })
        ..set(_firestore.collection('adminCodes').doc(normalizedCode), {
          'adminId': uid,
          'loginEmail': loginEmail,
          'createdAt': FieldValue.serverTimestamp(),
          'createdBy': _auth.currentUser?.uid,
        });
      await batch.commit();
      return LimitedAdminProfile(id: uid, name: trimmedName, isActive: true);
    } on FirebaseAuthException catch (error) {
      throw AppFailure(_authErrorMessage(error));
    } on FirebaseException catch (error) {
      if (createdAuthUser != null) {
        try {
          await createdAuthUser.delete();
        } on FirebaseAuthException catch (cleanupError) {
          throw AppFailure(
            'تعذر حفظ حساب الأدمن (${error.message ?? error.code})، '
            'كما تعذر حذف حساب الدخول الذي أُنشئ '
            '(${cleanupError.message ?? cleanupError.code}).',
          );
        }
      }
      throw AppFailure(error.message ?? 'تعذر إنشاء الأدمن المحدود.');
    } finally {
      await secondaryApp?.delete();
    }
  }

  String _authErrorMessage(FirebaseAuthException error) {
    return switch (error.code) {
      'weak-password' => 'كود الدخول ضعيف؛ اختر كود من 8 حروف وأرقام.',
      'operation-not-allowed' => 'فعّل تسجيل الدخول بالبريد وكلمة المرور في إعدادات Firebase Authentication.',
      _ => error.message ?? 'تعذر إنشاء حساب الأدمن.',
    };
  }

  @override
  Future<void> setLimitedAdminSuspended({
    required String adminId,
    required bool suspended,
  }) async {
    try {
      await _firestore.collection('users').doc(adminId).update({
        'status': suspended ? 'suspended' : 'active',
        'suspendedAt': suspended ? FieldValue.serverTimestamp() : null,
        'suspendedBy': suspended ? _auth.currentUser?.uid : null,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (error) {
      throw AppFailure(
        error.message ??
            (suspended ? 'تعذر إيقاف الأدمن.' : 'تعذر استرجاع الأدمن.'),
      );
    }
  }

  @override
  Future<RenewalByCodeOutcome> renewByCode(String code) async {
    final normalizedCode = code.trim().toUpperCase();
    if (!isValidLimitedAdminCode(normalizedCode)) {
      throw const AppFailure('اكتب الكود كامل، 8 حروف وأرقام.');
    }
    DocumentSnapshot<Map<String, dynamic>> snapshot;
    try {
      snapshot = await _firestore.collection('codes').doc(normalizedCode).get();
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر التحقق من الكود.');
    }
    final data = snapshot.data();
    if (data == null) {
      throw const AppFailure('الكود ده مش موجود، راجعه وحاول تاني.');
    }
    final now = DateTime.now();
    if (data['isUsed'] != true) {
      await _renewTeacherCode(normalizedCode, data, now);
      return const RenewalByCodeOutcome(RenewalByCodeKind.teacherCode);
    }
    final studentId = data['studentId'];
    if (studentId is! String || studentId.isEmpty) {
      throw const AppFailure('مش قادر أجدد الكود ده، كلم الأونر.');
    }
    await _renewStudentPlan(normalizedCode, studentId, data, now);
    return const RenewalByCodeOutcome(RenewalByCodeKind.studentPlan);
  }

  /// An unused code from a teacher's batch: its own validity moves one
  /// month from wherever it stands (or from today, if it already lapsed),
  /// so the teacher can still sell and activate it. The code document is
  /// the only thing read — it carries no student data.
  Future<void> _renewTeacherCode(
    String code,
    Map<String, dynamic> data,
    DateTime now,
  ) async {
    DateTime oneMonthFrom(Object? value) {
      final current = value is Timestamp ? value.toDate() : null;
      final base = current != null && current.isAfter(now) ? current : now;
      return addOneMonth(base);
    }

    try {
      await _firestore.collection('codes').doc(code).update({
        'expiresAt': Timestamp.fromDate(oneMonthFrom(data['expiresAt'])),
        if (data.containsKey('activationExpiresAt'))
          'activationExpiresAt': Timestamp.fromDate(
            oneMonthFrom(data['activationExpiresAt']),
          ),
        'lastLimitedRenewalBy': _auth.currentUser?.uid,
        'lastLimitedRenewalAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (error) {
      throw AppFailure(
        error.code == 'permission-denied'
            ? 'مش قادر أجدد الكود ده، كلم الأونر.'
            : error.message ?? 'تعذر تجديد الكود.',
      );
    }
  }

  /// A used student code: the student's plan moves one month, and the
  /// limited admin never reads the student record to do it.
  ///
  /// The new end date has to be computed without knowing the current one,
  /// so the rules do the knowing: they accept a date only when it lands
  /// one month past the later of the stored end date and today, and
  /// refuse everything else, including any date that would shorten the
  /// plan. Starting from the code's own expiry (the plan cannot end after
  /// it by more than the renewals already granted) and stepping forward
  /// in half-months reaches the one window the rules accept; every refused
  /// attempt writes nothing. What the admin learns is only that the
  /// renewal landed — no name, phone, grade or date is ever shown.
  Future<void> _renewStudentPlan(
    String code,
    String studentId,
    Map<String, dynamic> codeData,
    DateTime now,
  ) async {
    final codeExpiry = codeData['expiresAt'] is Timestamp
        ? (codeData['expiresAt'] as Timestamp).toDate()
        : now;
    final base = codeExpiry.isAfter(now) ? codeExpiry : now;
    var candidate = addOneMonth(base);
    // Half-month steps for up to eighteen months past the code's expiry:
    // enough for a plan the owner already renewed many times by hand.
    for (var attempt = 0; attempt < 36; attempt++) {
      try {
        await _firestore.collection('students').doc(studentId).update({
          'subscriptionEndsAt': Timestamp.fromDate(candidate),
          'lastLimitedRenewalBy': _auth.currentUser?.uid,
          'lastLimitedRenewalAt': FieldValue.serverTimestamp(),
          'lastLimitedRenewalCode': code,
        });
        return;
      } on FirebaseException catch (error) {
        if (error.code != 'permission-denied') {
          throw AppFailure(error.message ?? 'تعذر تجديد الكود.');
        }
        candidate = candidate.add(const Duration(days: 15));
      }
    }
    throw const AppFailure('مش قادر أجدد الكود ده، كلم الأونر.');
  }
}
