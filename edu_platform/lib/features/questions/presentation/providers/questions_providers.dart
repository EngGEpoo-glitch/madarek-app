import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/firestore_questions_repository.dart';
import '../../domain/models/student_question.dart';
import '../../domain/repositories/questions_repository.dart';

final questionsRepositoryProvider = Provider<QuestionsRepository>((ref) {
  if (Firebase.apps.isEmpty) {
    throw StateError('Firebase is not initialised in this test.');
  }
  return FirestoreQuestionsRepository(
    auth: FirebaseAuth.instance,
    firestore: FirebaseFirestore.instance,
  );
});

/// Questions the signed-in teacher has to answer, plus the ones answered.
final teacherQuestionsProvider = FutureProvider<List<StudentQuestion>>(
  (ref) => ref.watch(questionsRepositoryProvider).teacherQuestions(),
);
