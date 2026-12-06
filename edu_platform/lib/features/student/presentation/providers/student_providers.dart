import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/firestore_student_repository.dart';
import '../../domain/models/student_profile.dart';
import '../../domain/repositories/student_repository.dart';

final studentRepositoryProvider = Provider<StudentRepository>(
  (ref) => FirestoreStudentRepository(),
);

final currentStudentProvider = FutureProvider<StudentProfile>(
  (ref) => ref.watch(studentRepositoryProvider).getCurrentStudent(),
);
