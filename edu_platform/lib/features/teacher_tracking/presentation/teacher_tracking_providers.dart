import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/firestore_teacher_tracking_repository.dart';
import '../data/repositories/mock_teacher_tracking_repository.dart';
import '../domain/lecture_tracking.dart';
import '../domain/repositories/teacher_tracking_repository.dart';

final teacherTrackingRepositoryProvider = Provider<TeacherTrackingRepository>((
  ref,
) {
  if (Firebase.apps.isEmpty) return const MockTeacherTrackingRepository();
  return FirestoreTeacherTrackingRepository(
    auth: FirebaseAuth.instance,
    firestore: FirebaseFirestore.instance,
  );
});

/// One lecture's tracking, read once and kept for the session: switching
/// lectures back and forth, tabs, filters and search re-read nothing.
final lectureTrackingProvider =
    FutureProvider.family<LectureTrackingData, String>(
      (ref, lectureId) => ref
          .watch(teacherTrackingRepositoryProvider)
          .getLectureTracking(lectureId),
    );
