import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/error/failures.dart';
import '../domain/models/student_question.dart';
import '../domain/repositories/questions_repository.dart';

class FirestoreQuestionsRepository implements QuestionsRepository {
  FirestoreQuestionsRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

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
