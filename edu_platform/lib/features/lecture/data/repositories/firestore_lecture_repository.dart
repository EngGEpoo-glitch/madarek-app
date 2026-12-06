import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/error/exceptions.dart';
import '../../../../core/error/failures.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/lecture.dart';
import '../../domain/repositories/lecture_repository.dart';
import '../../../../core/data/user_profile_cache.dart';

class FirestoreLectureRepository implements LectureRepository {
  FirestoreLectureRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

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
