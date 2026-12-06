import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/firestore_support_repository.dart';
import '../../domain/models/support_report.dart';
import '../../domain/repositories/support_repository.dart';

final supportRepositoryProvider = Provider<SupportRepository>(
  (ref) => FirestoreSupportRepository(),
);

final supportReportsProvider = FutureProvider<List<SupportReport>>(
  (ref) => ref.watch(supportRepositoryProvider).getReports(),
);
