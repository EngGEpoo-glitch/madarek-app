import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../grading/presentation/providers/grading_providers.dart';
import '../../data/repositories/firestore_student_profile_repository.dart';
import '../../data/repositories/mock_student_profile_repository.dart';
import '../../domain/repositories/student_profile_repository.dart';
import '../../domain/student_profile.dart';

final studentProfileRepositoryProvider = Provider<StudentProfileRepository>((
  ref,
) {
  if (Firebase.apps.isEmpty) return MockStudentProfileRepository();
  return FirestoreStudentProfileRepository(
    gradingRepository: ref.watch(gradingRepositoryProvider),
    auth: FirebaseAuth.instance,
    firestore: FirebaseFirestore.instance,
  );
});

/// One student's profile, read when the teacher opens it.
final studentProfileProvider = FutureProvider.family<StudentProfile, String>((
  ref,
  studentId,
) => ref.watch(studentProfileRepositoryProvider).getStudentProfile(studentId));
