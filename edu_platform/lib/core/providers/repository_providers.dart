import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../device/device_binding.dart';
import '../../features/auth/data/repositories/firebase_auth_repository.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../../features/lecture/data/repositories/firestore_lecture_repository.dart';
import '../../features/lecture/domain/repositories/lecture_repository.dart';

final lectureRepositoryProvider = Provider<LectureRepository>(
  (ref) => FirestoreLectureRepository(),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => FirebaseAuthRepository(),
);

/// Writes and clears the phone a student's code is bound to.
final deviceBindingServiceProvider = Provider<DeviceBindingService>(
  (ref) => DeviceBindingService(),
);
