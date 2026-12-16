import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/error/exceptions.dart';
import '../../../../core/error/failures.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/lecture.dart';
import '../../domain/lecture_page.dart';
import '../../domain/lecture_title.dart';
import '../../domain/repositories/lecture_repository.dart';
import '../../../../core/data/user_profile_cache.dart';

class FirestoreLectureRepository implements LectureRepository {
  FirestoreLectureRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  /// Whether the lecture list asks Firestore for one page at a time.
  ///
  /// It stays off until the two composite indexes this query needs are live on
  /// the project (see firestore.indexes.json). Turning it on before that would
  /// make every lecture list fail with "The query requires an index"; the
  /// fallback below turns it into an honest full read instead, but the ordering
  /// is only correct page by page, so the switch is the real gate.
  static const pagingEnabled = false;

  @override
  Future<AppResult<void>> updateLectureTitle({
    required String lectureId,
    required String title,
  }) async {
    final refusal = lectureTitleRefusal(title);
    if (refusal != null) return AppError(AppFailure(refusal));
    try {
      // Only the title and the stamp move. The rules allow exactly these keys,
      // so a wider write would be refused rather than silently dropped.
      await _firestore.collection('lectures').doc(lectureId).update({
        'title': title.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return const AppSuccess(null);
    } on FirebaseException catch (error) {
      return AppError(
        AppFailure(error.message ?? 'تعذر حفظ عنوان المحاضرة.'),
      );
    }
  }

  @override
  Future<AppResult<LecturePage>> getLecturePage({
    Lecture? after,
    int limit = 20,
  }) async {
    if (!pagingEnabled) {
      final all = await getLectures();
      return all.fold(
        onSuccess: (lectures) => AppSuccess(
          LecturePage(items: List.unmodifiable(lectures), hasMore: false),
        ),
        onFailure: AppError.new,
      );
    }
    final user = _auth.currentUser;
    if (user == null) {
      return const AppError(AppFailure('سجل الدخول لعرض المحاضرات.'));
    }
    try {
      final scope = await _scopeFor(user);
      if (scope == null) return const AppSuccess(LecturePage.empty);
      var query = scope
          .orderBy('sequence')
          .orderBy(FieldPath.documentId)
          .limit(limit + 1);
      if (after != null) {
        query = scope
            .orderBy('sequence')
            .orderBy(FieldPath.documentId)
            .startAfter([after.sequence, after.id])
            .limit(limit + 1);
      }
      final snapshot = await query.get();
      return AppSuccess(
        LecturePage.from(snapshot.docs.map(_lectureFrom).toList(), limit),
      );
    } on FirebaseException catch (exception) {
      // A missing index must not close the list that works today: read it all,
      // one page, and let the switch wait for the index to be deployed.
      if (exception.code == 'failed-precondition') {
        final all = await getLectures();
        return all.fold(
          onSuccess: (lectures) => AppSuccess(
            LecturePage(items: List.unmodifiable(lectures), hasMore: false),
          ),
          onFailure: AppError.new,
        );
      }
      return AppError(AppFailure(exception.message ?? 'تعذر تحميل المحاضرات.'));
    } on AppException catch (exception) {
      return AppError(AppFailure(exception.message));
    }
  }

  /// The lectures a signed-in account may see, unordered.
  Future<Query<Map<String, dynamic>>?> _scopeFor(User user) async {
    final userData = await userProfileCache.profileFor(_firestore, user.uid);
    final role = userRoleFromString(userData['role'] as String?);
    if (role == null) return null;
    Query<Map<String, dynamic>> query = _firestore.collection('lectures');
    if (role == UserRole.teacher) {
      return query.where('teacherId', isEqualTo: user.uid);
    }
    if (role == UserRole.student) {
      final studentId = userData['studentId'];
      if (studentId is! String || studentId.isEmpty) return null;
      final studentData =
          (await _firestore.collection('students').doc(studentId).get()).data();
      final teacherId = studentData?['teacherId'];
      final grade = studentData?['grade'];
      if (teacherId is! String || grade is! num) return null;
      return query
          .where('teacherId', isEqualTo: teacherId)
          .where('grade', isEqualTo: grade.toInt());
    }
    return null;
  }

  Lecture _lectureFrom(DocumentSnapshot<Map<String, dynamic>> document) =>
      Lecture.fromJson({
        ...document.data() ?? const <String, dynamic>{},
        'id': document.id,
        if (document.data()?['createdAt'] is Timestamp)
          'createdAt': (document.data()!['createdAt'] as Timestamp).toDate(),
      });

  @override
  Future<AppResult<List<Lecture>>> getLectures() async {
    final user = _auth.currentUser;
    if (user == null) {
      return const AppError(AppFailure('سجل الدخول لعرض المحاضرات.'));
    }

    try {
      final userData = await userProfileCache.profileFor(_firestore, user.uid);
      final role = userRoleFromString(userData['role'] as String?);
      if (role == null) {
        return const AppError(AppFailure('تعذر تحديد صلاحية الحساب.'));
      }

      Query<Map<String, dynamic>> query = _firestore.collection('lectures');
      if (role == UserRole.teacher) {
        query = query.where('teacherId', isEqualTo: user.uid);
      } else if (role == UserRole.student) {
        final studentId = userData['studentId'];
        if (studentId is! String || studentId.isEmpty) {
          return const AppSuccess(<Lecture>[]);
        }
        final studentData =
            (await _firestore.collection('students').doc(studentId).get())
                .data();
        final teacherId = studentData?['teacherId'];
        final grade = studentData?['grade'];
        if (teacherId is! String || grade is! num) {
          return const AppError(
            AppFailure('بيانات الصف أو المدرس غير صالحة لحساب الطالب.'),
          );
        }
        query = query
            .where('teacherId', isEqualTo: teacherId)
            .where('grade', isEqualTo: grade.toInt());
      }

      final snapshot = await query.get();
      final lectures = snapshot.docs
          .map(
            (document) => Lecture.fromJson({
              ...document.data(),
              'id': document.id,
              if (document.data()['createdAt'] is Timestamp)
                'createdAt': (document.data()['createdAt'] as Timestamp)
                    .toDate(),
            }),
          )
          .toList();

      lectures.sort((left, right) {
        final sequenceOrder = left.sequence.compareTo(right.sequence);
        if (sequenceOrder != 0) return sequenceOrder;
        return left.id.compareTo(right.id);
      });

      return AppSuccess(List.unmodifiable(lectures));
    } on FirebaseException catch (exception) {
      return AppError(AppFailure(exception.message ?? 'تعذر تحميل المحاضرات.'));
    } on AppException catch (exception) {
      return AppError(AppFailure(exception.message));
    } on FormatException catch (exception) {
      return AppError(AppFailure(exception.message));
    }
  }
}
