import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/repositories/firestore_admin_teachers_repository.dart';
import '../../data/repositories/mock_admin_teachers_repository.dart';
import '../../domain/models/admin_teacher_students.dart';
import '../../domain/repositories/admin_teachers_repository.dart';
import 'admin_providers.dart';

final adminTeachersRepositoryProvider = Provider<AdminTeachersRepository>((
  ref,
) {
  if (Firebase.apps.isEmpty) return MockAdminTeachersRepository();
  return FirestoreAdminTeachersRepository(
    firestore: FirebaseFirestore.instance,
    adminRepository: ref.watch(adminRepositoryProvider),
  );
});

final adminTeachersProvider = FutureProvider<List<AdminTeacherSummary>>(
  (ref) => ref.watch(adminTeachersRepositoryProvider).getTeachers(),
);

final adminTeacherStudentsProvider =
    FutureProvider.family<List<AdminStudentRow>, String>(
      (ref, teacherId) =>
          ref.watch(adminTeachersRepositoryProvider).getStudents(teacherId),
    );

/// Hands one generated export file to the admin. The file is written to
/// the app's temporary folder on the admin's own device and shared only
/// through the system share sheet the admin picks from; the app uploads
/// it nowhere.
abstract interface class ExportSharer {
  Future<void> share({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  });
}

class DeviceExportSharer implements ExportSharer {
  const DeviceExportSharer();

  @override
  Future<void> share({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final directory = await getTemporaryDirectory();
    final file = File('${directory.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path, mimeType: mimeType)]),
    );
  }
}

final exportSharerProvider = Provider<ExportSharer>(
  (ref) => const DeviceExportSharer(),
);
