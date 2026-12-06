import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../shared/models/parent_report.dart';
import '../../data/repositories/firestore_parent_reports_repository.dart';
import '../../data/repositories/mock_parent_reports_repository.dart';
import '../../domain/repositories/parent_reports_repository.dart';

final parentReportsRepositoryProvider = Provider<ParentReportsRepository>((
  ref,
) {
  if (Firebase.apps.isEmpty) return MockParentReportsRepository();
  return FirestoreParentReportsRepository(
    auth: FirebaseAuth.instance,
    firestore: FirebaseFirestore.instance,
  );
});

/// The teacher's students, with the phone the report would go to.
final teacherStudentsProvider = FutureProvider<List<ParentReportStudent>>(
  (ref) => ref.watch(parentReportsRepositoryProvider).getTeacherStudents(),
);

/// Opens a link outside the app. Injected so tests can check the exact link
/// without a platform channel.
final externalLauncherProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);
