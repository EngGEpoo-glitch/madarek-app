import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../../../core/error/failures.dart';
import '../../domain/models/admin_stats.dart';
import '../../domain/models/subscription_package.dart';
import '../../domain/models/teacher_profile.dart';
import '../../domain/code_batches.dart';
import '../../domain/repositories/admin_repository.dart';

class FirestoreAdminRepository implements AdminRepository {
  FirestoreAdminRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  static const _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  /// Days a generated code stays activatable.
  static const codeActivationDays = 7;

  @override
  Future<AdminStats> getStats() async {
    // Platform stats include the student total, so they are the owner's
    // alone: a limited admin has no student section at all, and this
    // must not even query the students collection for them.
    if (await _isLimitedAdmin()) {
      throw const AppFailure('إحصاءات المنصة من الأونر بس.');
    }
    try {
      final results = await Future.wait([
        _firestore.collection('teachers').count().get(),
        _firestore.collection('students').count().get(),
      ]);
      return AdminStats(
        totalTeachers: results[0].count ?? 0,
        totalStudents: results[1].count ?? 0,
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل إحصاءات المنصة.');
    }
  }

  @override
  Future<TeacherPage> getTeachers({
    int pageSize = AdminRepository.pageSize,
    String? cursor,
  }) async {
    try {
      // Pages follow the document id, the order every query has without an
      // index, so a school with hundreds of teachers is never read in one go.
      final Query<Map<String, dynamic>> ordered = _firestore
          .collection('teachers')
          .orderBy('__name__');
      final query = cursor == null || cursor.isEmpty
          ? ordered.limit(pageSize + 1)
          : ordered.startAfter([cursor]).limit(pageSize + 1);
      final snapshot = await query.get();
      final documents = snapshot.docs.take(pageSize).toList();
      final hasMore = snapshot.docs.length > pageSize;
      final teachers = documents
          .map((document) {
            final data = document.data();
            return TeacherProfile(
              id: document.id,
              name: data['name'] as String? ?? '',
              email: data['email'] as String? ?? '',
              phone: data['phone'] as String? ?? '',
              subject: data['subject'] as String? ?? '',
              allowedGrades: (data['allowedGrades'] as List<dynamic>? ?? [])
                  .whereType<num>()
                  .map((grade) => grade.toInt())
                  .toList(growable: false),
              isActive: data['status'] == 'active',
              // The stored counter is only ever written when the teacher is
              // created, so it sits at zero for every teacher who has students.
              // The number is counted from the students themselves instead.
              studentCount: 0,
            );
          })
          .toList(growable: false);
      // A limited admin never sees student counts, so do not query the
      // students collection for them at all: the count stays zero and
      // the limited teacher list does not render it.
      if (await _isLimitedAdmin()) {
        return TeacherPage(
          teachers: teachers,
          hasMore: hasMore,
          cursor: documents.isEmpty ? cursor : documents.last.id,
        );
      }
      final counts = await Future.wait(
        teachers.map((teacher) => _studentCount(teacher.id)),
      );
      return TeacherPage(
        teachers: [
          for (final (index, teacher) in teachers.indexed)
            teacher.copyWith(studentCount: counts[index]),
        ],
        hasMore: hasMore,
        cursor: documents.isEmpty ? cursor : documents.last.id,
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل قائمة المدرسين.');
    }
  }

  /// How many students a teacher actually has. One count per teacher, and a
  /// teacher whose count cannot be read is shown as zero rather than breaking
  /// the whole list.
  Future<int> _studentCount(String teacherId) async {
    try {
      final result = await _firestore
          .collection('students')
          .where('teacherId', isEqualTo: teacherId)
          .count()
          .get();
      return result.count ?? 0;
    } on FirebaseException {
      return 0;
    }
  }

  @override
  Future<TeacherProfile> saveTeacher({
    String? teacherId,
    required String name,
    required String email,
    required String phone,
    required List<int> allowedGrades,
    String? initialPassword,
    String subject = '',
  }) async {
    final teachers = _firestore.collection('teachers');
    final isNewTeacher = teacherId == null || teacherId.isEmpty;
    if (isNewTeacher &&
        (initialPassword == null || initialPassword.length < 6)) {
      throw const AppFailure(
        'كلمة المرور الأولية يجب أن تكون 6 أحرف على الأقل.',
      );
    }

    final values = {
      'name': name.trim(),
      'email': email.trim(),
      'phone': phone.trim(),
      'subject': subject.trim(),
      'allowedGrades': allowedGrades,
      // Only a new teacher starts active. Editing an archived teacher
      // keeps them archived; restoring is its own explicit action.
      if (isNewTeacher) 'status': 'active',
    };

    FirebaseApp? secondaryApp;
    User? createdAuthUser;
    try {
      late final DocumentReference<Map<String, dynamic>> teacherRef;
      if (isNewTeacher) {
        secondaryApp = await Firebase.initializeApp(
          name: 'teacher-account-${DateTime.now().microsecondsSinceEpoch}',
          options: Firebase.app().options,
        );
        final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
        final credential = await secondaryAuth.createUserWithEmailAndPassword(
          email: email.trim(),
          password: initialPassword!,
        );
        createdAuthUser = credential.user;
        if (createdAuthUser == null) {
          throw const AppFailure('تعذر إنشاء حساب تسجيل الدخول للمدرس.');
        }
        teacherRef = teachers.doc(createdAuthUser.uid);
      } else {
        teacherRef = teachers.doc(teacherId);
      }

      final userRef = _firestore.collection('users').doc(teacherRef.id);
      final existing = await teacherRef.get();
      final batch = _firestore.batch()
        ..set(teacherRef, {
          ...values,
          'studentCount':
              (existing.data()?['studentCount'] as num?)?.toInt() ?? 0,
          if (!existing.exists) 'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true))
        ..set(userRef, {
          'role': 'teacher',
          'name': name.trim(),
          'email': email.trim(),
          if (!existing.exists) 'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      await batch.commit();

      return TeacherProfile(
        id: teacherRef.id,
        name: name.trim(),
        email: email.trim(),
        phone: phone.trim(),
        subject: subject.trim(),
        allowedGrades: List.unmodifiable(allowedGrades),
        isActive: existing.data()?['status'] == 'active' || !existing.exists,
        studentCount: (existing.data()?['studentCount'] as num?)?.toInt() ?? 0,
      );
    } on FirebaseAuthException catch (error) {
      throw AppFailure(_authErrorMessage(error));
    } on FirebaseException catch (error) {
      if (createdAuthUser != null) {
        try {
          await createdAuthUser.delete();
        } on FirebaseAuthException catch (cleanupError) {
          throw AppFailure(
            'تعذر حفظ بيانات المدرس (${error.message ?? error.code})، '
            'كما تعذر حذف حساب الدخول الذي أُنشئ '
            '(${cleanupError.message ?? cleanupError.code}).',
          );
        }
      }
      throw AppFailure(error.message ?? 'تعذر حفظ بيانات المدرس.');
    } finally {
      await secondaryApp?.delete();
    }
  }

  String _authErrorMessage(FirebaseAuthException error) {
    return switch (error.code) {
      'email-already-in-use' => 'هذا البريد الإلكتروني مسجل مسبقًا.',
      'invalid-email' => 'صيغة البريد الإلكتروني غير صحيحة.',
      'weak-password' => 'كلمة المرور ضعيفة؛ استخدم 6 أحرف على الأقل.',
      'operation-not-allowed' => 'فعّل تسجيل الدخول بالبريد وكلمة المرور في إعدادات Firebase Authentication.',
      _ => error.message ?? 'تعذر إنشاء حساب المدرس.',
    };
  }

  @override
  Future<List<SubscriptionPackage>> getPackages() async {
    try {
      final snapshot = await _firestore.collection('packages').get();
      return snapshot.docs
          .map((document) {
            final data = document.data();
            return SubscriptionPackage(
              id: document.id,
              name: data['name'] as String? ?? '',
              codeCount: (data['codeCount'] as num?)?.toInt() ?? 0,
              durationDays: (data['durationDays'] as num?)?.toInt() ?? 0,
              price: (data['price'] as num?)?.toDouble() ?? 0,
            );
          })
          .toList(growable: false);
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل الباقات.');
    }
  }

  @override
  Future<SubscriptionPackage> createPackage({
    required String name,
    required int codeCount,
    required int durationDays,
    required double price,
  }) async {
    try {
      final reference = await _firestore.collection('packages').add({
        'name': name.trim(),
        'codeCount': codeCount,
        'durationDays': durationDays,
        'price': price,
        'createdAt': FieldValue.serverTimestamp(),
        'createdBy': _auth.currentUser?.uid,
      });
      return SubscriptionPackage(
        id: reference.id,
        name: name.trim(),
        codeCount: codeCount,
        durationDays: durationDays,
        price: price,
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر إنشاء الباقة.');
    }
  }

  @override
  Future<void> deletePackage(String packageId) async {
    try {
      await _firestore.collection('packages').doc(packageId).delete();
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر مسح الباقة.');
    }
  }

  @override
  Future<void> setTeacherArchived({
    required String teacherId,
    required bool archived,
  }) async {
    try {
      await _firestore.collection('teachers').doc(teacherId).update({
        'status': archived ? 'archived' : 'active',
        'archivedAt': archived ? FieldValue.serverTimestamp() : null,
        'archivedBy': archived ? _auth.currentUser?.uid : null,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (error) {
      throw AppFailure(
        error.message ??
            (archived ? 'تعذر أرشفة المدرس.' : 'تعذر استرجاع المدرس.'),
      );
    }
  }

  /// True when the signed-in account is a limited admin. Their code
  /// generation is batch-only: the rules refuse a single code from them,
  /// so the request is shaped as a batch here instead of failing there.
  Future<bool> _isLimitedAdmin() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return false;
    try {
      final profile = await _firestore.collection('users').doc(uid).get();
      return profile.data()?['role'] == 'limitedAdmin';
    } on FirebaseException {
      return false;
    }
  }

  @override
  Future<List<String>> generateCodes({
    required String teacherId,
    required String packageId,
    required int count,
  }) async {
    if (count < 1) {
      throw const AppFailure('عدد الأكواد لازم يكون ١ على الأقل.');
    }
    final limitedAdmin = await _isLimitedAdmin();
    if (limitedAdmin && count < 2) {
      throw const AppFailure(
        'الأدمن المحدود بيولّد باقة أكواد كاملة، كودين على الأقل. الكود المفرد من الأونر بس.',
      );
    }
    try {
      final teacherRef = _firestore.collection('teachers').doc(teacherId);
      final packageRef = _firestore.collection('packages').doc(packageId);
      final teacherSnapshot = await teacherRef.get();
      final packageSnapshot = await packageRef.get();
      if (!teacherSnapshot.exists || !packageSnapshot.exists) {
        throw const AppFailure('اختر مدرسًا وباقة صالحين قبل توليد الأكواد.');
      }

      final packageData = packageSnapshot.data();
      // Stamped on every generated code so an enrolling student can see
      // the teacher's name without reading teachers/{id}, which stays
      // admin/teacher-only. The rules require it to equal the stored
      // name exactly, so it is copied verbatim, never trimmed.
      final teacherName = teacherSnapshot.data()?['name'];
      final durationDays = (packageData?['durationDays'] as num?)?.toInt();
      final allowedGrades =
          (teacherSnapshot.data()?['allowedGrades'] as List<dynamic>? ?? [])
              .whereType<num>()
              .map((grade) => grade.toInt())
              .toList(growable: false);
      if (durationDays == null || durationDays < 1) {
        throw const AppFailure('مدة الباقة غير صالحة.');
      }
      if (allowedGrades.isEmpty) {
        throw const AppFailure('يجب تعيين صف دراسي واحد على الأقل للمدرس.');
      }

      // Any count the admin chooses, written in chunks a Firestore
      // transaction can hold. Codes from chunks that already landed are
      // returned even if a later chunk fails, so the admin sees exactly
      // what was created instead of losing the list.
      final generated = <String>[];
      try {
        final chunkSizes = limitedAdmin
            ? limitedCodeBatchSizes(count)
            : codeBatchSizes(count);
        for (final chunkSize in chunkSizes) {
          generated.addAll(
            await _generateChunk(
              chunkSize,
              teacherId: teacherId,
              packageId: packageId,
              allowedGrades: allowedGrades,
              durationDays: durationDays,
              teacherName: teacherName,
              asLimitedBatch: limitedAdmin,
            ),
          );
        }
      } on AppFailure {
        if (generated.isEmpty) rethrow;
        return generated;
      }
      return generated;
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر توليد الأكواد.');
    }
  }

  Future<List<String>> _generateChunk(
    int count, {
    required String teacherId,
    required String packageId,
    required List<int> allowedGrades,
    required int durationDays,
    required Object? teacherName,
    bool asLimitedBatch = false,
  }) async {
    for (var attempt = 0; attempt < 5; attempt++) {
      final codes = _createUniqueCodes(count);
      final references = codes
          .map((code) => _firestore.collection('codes').doc(code))
          .toList(growable: false);
      final now = DateTime.now();
      // Two different clocks: the code must be activated within seven
      // days of generation, and the package itself runs for durationDays
      // from activation. expiresAt stays as the outer bound older builds
      // already check.
      final expiresAt = now.add(
        Duration(days: durationDays + codeActivationDays),
      );
      final activationExpiresAt = now.add(
        const Duration(days: codeActivationDays),
      );
      final collision = await _firestore.runTransaction<bool>((
        transaction,
      ) async {
        final snapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
        for (final reference in references) {
          snapshots.add(await transaction.get(reference));
        }
        if (snapshots.any((snapshot) => snapshot.exists)) return true;
        // A generated code must never collide with a limited admin's
        // login code: the shared login field would sign the wrong person
        // in. The rules check the reverse direction at admin creation;
        // this is the generation side of the same guard.
        for (final code in codes) {
          final adminCode = await transaction.get(
            _firestore.collection('adminCodes').doc(code),
          );
          if (adminCode.exists) return true;
        }

        final createdAt = FieldValue.serverTimestamp();
        // A limited admin's chunk carries its batch manifest in the same
        // transaction: the rules accept each code only when the manifest
        // names it and at least two of the batch's codes are really being
        // created together, which is what makes a single code impossible
        // rather than merely hidden in the UI.
        final batchRef = asLimitedBatch
            ? _firestore.collection('codeBatches').doc()
            : null;
        if (batchRef != null) {
          transaction.set(batchRef, {
            'createdBy': _auth.currentUser?.uid,
            'teacherId': teacherId,
            'packageId': packageId,
            'count': codes.length,
            'codes': codes,
            'createdAt': createdAt,
          });
        }
        for (var index = 0; index < references.length; index++) {
          transaction.set(references[index], {
            'code': codes[index],
            if (batchRef != null) 'batchId': batchRef.id,
            'teacherId': teacherId,
            if (teacherName is String && teacherName.trim().isNotEmpty)
              'teacherName': teacherName,
            'packageId': packageId,
            'allowedGrades': allowedGrades,
            'isUsed': false,
            'expiresAt': Timestamp.fromDate(expiresAt),
            'activationExpiresAt': Timestamp.fromDate(activationExpiresAt),
            'durationDays': durationDays,
            'createdAt': createdAt,
          });
        }
        return false;
      });

      if (!collision) return codes;
    }

    throw const AppFailure('تعذر إنشاء أكواد فريدة. أعد المحاولة.');
  }

  List<String> _createUniqueCodes(int count) {
    final random = Random.secure();
    final codes = <String>{};
    while (codes.length < count) {
      codes.add(
        List.generate(
          8,
          (_) => _codeAlphabet[random.nextInt(_codeAlphabet.length)],
        ).join(),
      );
    }
    return codes.toList(growable: false);
  }
}
