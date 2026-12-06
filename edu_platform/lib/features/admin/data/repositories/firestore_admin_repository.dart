import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../../../core/error/failures.dart';
import '../../domain/models/admin_stats.dart';
import '../../domain/models/subscription_package.dart';
import '../../domain/models/teacher_profile.dart';
import '../../domain/repositories/admin_repository.dart';

class FirestoreAdminRepository implements AdminRepository {
  FirestoreAdminRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    FirebaseStorage? storage,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance,
       _storage = storage ?? FirebaseStorage.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final FirebaseStorage _storage;
  static const _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const _codeBatchSize = 50;
  static const _demoSeedId = 'phase6-demo-mohamed-ayman-v1';

  @override
  Future<AdminStats> getStats() async {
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
  Future<List<TeacherProfile>> getTeachers() async {
    try {
      final snapshot = await _firestore.collection('teachers').get();
      return snapshot.docs
          .map((document) {
            final data = document.data();
            return TeacherProfile(
              id: document.id,
              name: data['name'] as String? ?? '',
              email: data['email'] as String? ?? '',
              phone: data['phone'] as String? ?? '',
              allowedGrades: (data['allowedGrades'] as List<dynamic>? ?? [])
                  .whereType<num>()
                  .map((grade) => grade.toInt())
                  .toList(growable: false),
              isActive: data['status'] == 'active',
              studentCount: (data['studentCount'] as num?)?.toInt() ?? 0,
            );
          })
          .toList(growable: false);
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل قائمة المدرسين.');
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
      'allowedGrades': allowedGrades,
      'status': 'active',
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
        allowedGrades: List.unmodifiable(allowedGrades),
        isActive: true,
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
  Future<List<String>> generateCodes({
    required String teacherId,
    required String packageId,
  }) async {
    try {
      final teacherRef = _firestore.collection('teachers').doc(teacherId);
      final packageRef = _firestore.collection('packages').doc(packageId);
      final teacherSnapshot = await teacherRef.get();
      final packageSnapshot = await packageRef.get();
      if (!teacherSnapshot.exists || !packageSnapshot.exists) {
        throw const AppFailure('اختر مدرسًا وباقة صالحين قبل توليد الأكواد.');
      }

      final packageData = packageSnapshot.data();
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

      for (var attempt = 0; attempt < 5; attempt++) {
        final codes = _createUniqueCodes(_codeBatchSize);
        final references = codes
            .map((code) => _firestore.collection('codes').doc(code))
            .toList(growable: false);
        final expiresAt = DateTime.now().add(Duration(days: durationDays));
        final collision = await _firestore.runTransaction<bool>((
          transaction,
        ) async {
          final snapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
          for (final reference in references) {
            snapshots.add(await transaction.get(reference));
          }
          if (snapshots.any((snapshot) => snapshot.exists)) return true;

          final createdAt = FieldValue.serverTimestamp();
          for (var index = 0; index < references.length; index++) {
            transaction.set(references[index], {
              'code': codes[index],
              'teacherId': teacherId,
              'packageId': packageId,
              'allowedGrades': allowedGrades,
              'isUsed': false,
              'expiresAt': Timestamp.fromDate(expiresAt),
              'createdAt': createdAt,
            });
          }
          return false;
        });

        if (!collision) return codes;
      }

      throw const AppFailure('تعذر إنشاء أكواد فريدة. أعد المحاولة.');
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر توليد الأكواد.');
    }
  }

  @override
  Future<int> ensureDemoLectureSeeded({required String teacherName}) async {
    final admin = _auth.currentUser;
    if (admin == null) throw const AppFailure('سجّل الدخول كمسؤول أولًا.');

    Reference? uploadedPdf;
    try {
      final adminProfile = await _firestore
          .collection('users')
          .doc(admin.uid)
          .get();
      if (adminProfile.data()?['role'] != 'admin') {
        throw const AppFailure('هذه العملية متاحة لمسؤول المنصة فقط.');
      }

      final lectureReference = _firestore
          .collection('lectures')
          .doc(_demoSeedId);
      if ((await lectureReference.get()).exists) return 0;

      final normalizedSearchName = _normalizeTeacherName(teacherName);
      final teachers = await _firestore.collection('teachers').get();
      final matches = teachers.docs.where((document) {
        final name = document.data()['name'];
        return name is String &&
            _normalizeTeacherName(name).contains(normalizedSearchName);
      }).toList();
      if (matches.isEmpty) {
        throw AppFailure('لم يتم العثور على المدرس "$teacherName".');
      }
      if (matches.length > 1) {
        throw AppFailure(
          'وجد أكثر من مدرس باسم قريب من "$teacherName"، '
          'عدّل الاسم ليكون مميزًا.',
        );
      }

      final teacherDocument = matches.single;
      final allowedGrades =
          (teacherDocument.data()['allowedGrades'] as List<dynamic>? ?? [])
              .whereType<num>()
              .map((grade) => grade.toInt())
              .where((grade) => grade >= 1 && grade <= 12)
              .toSet()
              .toList()
            ..sort();
      if (allowedGrades.isEmpty) {
        throw const AppFailure('عيّن صفًا دراسيًا للمدرس قبل زرع المحاضرات.');
      }

      final existingLectures = await _firestore
          .collection('lectures')
          .where('teacherId', isEqualTo: teacherDocument.id)
          .get();
      final sameGrade =
          existingLectures.docs
              .where(
                (document) => document.data()['grade'] == allowedGrades.first,
              )
              .toList()
            ..sort((left, right) {
              final leftSequence =
                  (left.data()['sequence'] as num?)?.toInt() ?? 0;
              final rightSequence =
                  (right.data()['sequence'] as num?)?.toInt() ?? 0;
              return leftSequence.compareTo(rightSequence);
            });
      final previousLecture = sameGrade.isEmpty ? null : sameGrade.last;
      final sequence =
          ((previousLecture?.data()['sequence'] as num?)?.toInt() ?? 0) + 1;
      final pdfReference = _storage.ref().child(
        'lectures/${lectureReference.id}/demo-handout-'
        '${DateTime.now().microsecondsSinceEpoch}.pdf',
      );
      final upload = await pdfReference.putData(
        _demoPdfBytes(),
        SettableMetadata(contentType: 'application/pdf'),
      );
      uploadedPdf = pdfReference;

      final didCreate = await _firestore.runTransaction<bool>((
        transaction,
      ) async {
        if ((await transaction.get(lectureReference)).exists) return false;
        transaction
          ..set(lectureReference, {
            'title': 'مقدمة في الأحياء - محاضرة تجريبية',
            'teacherId': teacherDocument.id,
            'grade': allowedGrades.first,
            'sequence': sequence,
            'previousLectureId': previousLecture?.id,
            'videoUrl': 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
            'createdAt': FieldValue.serverTimestamp(),
            'demoSeedId': _demoSeedId,
          })
          ..set(lectureReference.collection('files').doc('demo-pdf'), {
            'name': 'ملزمة تجريبية.pdf',
            'size': upload.totalBytes,
            'storagePath': pdfReference.fullPath,
            'createdAt': FieldValue.serverTimestamp(),
          });
        return true;
      });
      if (!didCreate) {
        await pdfReference.delete();
        uploadedPdf = null;
        return 0;
      }
      uploadedPdf = null;
      return 1;
    } on FirebaseException catch (error) {
      if (uploadedPdf != null) {
        try {
          await uploadedPdf.delete();
        } on FirebaseException catch (cleanupError) {
          throw AppFailure(
            'تعذر حفظ بيانات المحاضرات (${error.message ?? error.code})، '
            'كما تعذر حذف ملف PDF التجريبي '
            '(${cleanupError.message ?? cleanupError.code}).',
          );
        }
      }
      throw AppFailure(
        error.message ?? 'تعذر إضافة المحاضرات التجريبية إلى Firestore.',
      );
    }
  }

  String _normalizeTeacherName(String name) => name
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ى', 'ي')
      .toLowerCase();

  Uint8List _demoPdfBytes() {
    const content = 'BT /F1 18 Tf 40 760 Td (Madarek Demo Handout) Tj ET';
    final bodies = [
      '<< /Type /Catalog /Pages 2 0 R >>',
      '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
          '/Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',
      '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
      '<< /Length ${utf8.encode(content).length} >>\nstream\n$content\nendstream',
    ];
    final output = StringBuffer('%PDF-1.4\n');
    final offsets = <int>[];
    var byteOffset = utf8.encode(output.toString()).length;
    for (var index = 0; index < bodies.length; index++) {
      offsets.add(byteOffset);
      final object = '${index + 1} 0 obj\n${bodies[index]}\nendobj\n';
      output.write(object);
      byteOffset += utf8.encode(object).length;
    }
    final xrefOffset = byteOffset;
    output
      ..write('xref\n0 ${bodies.length + 1}\n')
      ..write('0000000000 65535 f \n');
    for (final offset in offsets) {
      output.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
    }
    output
      ..write('trailer\n<< /Size ${bodies.length + 1} /Root 1 0 R >>\n')
      ..write('startxref\n$xrefOffset\n%%EOF\n');
    return Uint8List.fromList(utf8.encode(output.toString()));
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
