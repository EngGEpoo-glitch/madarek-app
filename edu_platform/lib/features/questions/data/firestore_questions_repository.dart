import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/data/paged_result.dart';
import '../../../core/error/failures.dart';
import '../domain/models/student_question.dart';
import '../domain/repositories/questions_repository.dart';

class FirestoreQuestionsRepository implements QuestionsRepository {
  FirestoreQuestionsRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  /// Whether the teacher's list asks Firestore for one page at a time.
  ///
  /// Off until the composite index it needs (teacherId, status, createdAt) is
  /// live on the project. The fallback below means a missing index can never
  /// close a list that works today; the switch is what keeps the page order
  /// honest, because that order only comes from the server.
  static const pagingEnabled = false;

  @override
  Future<PagedResult<StudentQuestion>> teacherQuestionsPage({
    StudentQuestion? after,
    int limit = 20,
  }) async {
    if (!pagingEnabled) {
      final all = await teacherQuestions();
      return PagedResult<StudentQuestion>(
        items: List.unmodifiable(all),
        hasMore: false,
      );
    }
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول أولًا.');
    try {
      var query = _firestore
          .collection('questions')
          .where('teacherId', isEqualTo: user.uid)
          // 'open' sorts after 'answered', so descending puts the open ones
          // first - the same order the list used when it was sorted in Dart.
          .orderBy('status', descending: true)
          .orderBy('createdAt', descending: true)
          .orderBy(FieldPath.documentId);
      final cursorDate = after?.createdAt;
      if (after != null && cursorDate != null) {
        query = query.startAfter([
          after.status,
          Timestamp.fromDate(cursorDate),
          after.id,
        ]);
      }
      final snapshot = await query.limit(limit + 1).get();
      final questions = <StudentQuestion>[];
      for (final document in snapshot.docs) {
        final question = StudentQuestion.tryParse(document.id, document.data());
        if (question != null) questions.add(question);
      }
      return pageOf<StudentQuestion>(questions, limit);
    } on FirebaseException catch (error) {
      if (error.code == 'failed-precondition') {
        final all = await teacherQuestions();
        return PagedResult<StudentQuestion>(
          items: List.unmodifiable(all),
          hasMore: false,
        );
      }
      throw AppFailure(error.message ?? 'تعذر تحميل أسئلة الطلاب.');
    }
  }

  @override
  Future<List<StudentQuestion>> teacherQuestions() async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول أولًا.');
    try {
      // One equality filter only: adding a status filter here would need a
      // composite index, and the list is short enough to split in Dart.
      final snapshot = await _firestore
          .collection('questions')
          .where('teacherId', isEqualTo: user.uid)
          .get();
      final questions = <StudentQuestion>[];
      for (final document in snapshot.docs) {
        final question = StudentQuestion.tryParse(document.id, document.data());
        if (question != null) questions.add(question);
      }
      questions.sort((left, right) {
        if (left.isOpen != right.isOpen) return left.isOpen ? -1 : 1;
        final leftDate = left.createdAt;
        final rightDate = right.createdAt;
        if (leftDate == null && rightDate == null) return 0;
        if (leftDate == null) return 1;
        if (rightDate == null) return -1;
        return rightDate.compareTo(leftDate);
      });
      return questions;
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل أسئلة الطلاب.');
    }
  }

  @override
  Future<void> answer(String questionId, String answer) async {
    final text = answer.trim();
    if (text.isEmpty) throw const AppFailure('اكتب ردًا أولًا.');
    if (text.length > 2000) {
      throw const AppFailure('الرد طويل جدًا. اختصره قليلًا.');
    }
    try {
      await _firestore.collection('questions').doc(questionId).update({
        'answer': text,
        'status': 'answered',
        'answeredAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر حفظ الرد.');
    }
  }
}
