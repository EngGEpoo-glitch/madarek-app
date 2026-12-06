import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/update_source.dart';
import '../../domain/app_update.dart';

final updateSourceProvider = Provider<UpdateSource>((ref) => HttpUpdateSource());

/// The build this phone is running. Null when it cannot be read.
final installedBuildProvider = FutureProvider<InstalledBuild?>(
  (ref) => ref.watch(updateSourceProvider).installedBuild(),
);

/// The newer build to offer, or null when the app is current, the phone is
/// offline or anything about the check failed. Checked once per app launch.
final availableUpdateProvider = FutureProvider<LatestBuild?>((ref) async {
  final source = ref.watch(updateSourceProvider);
  final installed = await ref.watch(installedBuildProvider.future);
  if (installed == null) return null;
  final latest = await source.latestBuild();
  return isUpdateAvailable(installed, latest) ? latest : null;
});
