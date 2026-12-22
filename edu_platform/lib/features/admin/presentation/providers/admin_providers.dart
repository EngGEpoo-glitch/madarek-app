import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failures.dart';

import '../../data/repositories/firestore_admin_repository.dart';
import '../../data/repositories/firestore_limited_admins_repository.dart';
import '../../data/repositories/mock_admin_repository.dart';
import '../../data/repositories/mock_limited_admins_repository.dart';
import '../../domain/models/admin_stats.dart';
import '../../domain/models/subscription_package.dart';
import '../../domain/models/teacher_profile.dart';
import '../../domain/models/limited_admin.dart';
import '../../domain/repositories/admin_repository.dart';
import '../../domain/repositories/limited_admins_repository.dart';

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  if (Firebase.apps.isEmpty) return MockAdminRepository();
  return FirestoreAdminRepository(
    firestore: FirebaseFirestore.instance,
    auth: FirebaseAuth.instance,
  );
});

final limitedAdminsRepositoryProvider = Provider<LimitedAdminsRepository>((
  ref,
) {
  if (Firebase.apps.isEmpty) return MockLimitedAdminsRepository();
  return FirestoreLimitedAdminsRepository(
    firestore: FirebaseFirestore.instance,
    auth: FirebaseAuth.instance,
  );
});

final limitedAdminsProvider = FutureProvider<List<LimitedAdminProfile>>(
  (ref) => ref.watch(limitedAdminsRepositoryProvider).getLimitedAdmins(),
);

final adminStatsProvider = FutureProvider<AdminStats>(
  (ref) => ref.watch(adminRepositoryProvider).getStats(),
);

/// The teachers the admin's list is showing: the pages read so far, and
/// whether another one is waiting.
class TeacherListState {
  const TeacherListState({
    required this.teachers,
    required this.hasMore,
    this.loadingMore = false,
  });

  final List<TeacherProfile> teachers;
  final bool hasMore;
  final bool loadingMore;
}

/// Every teacher, read page by page. The screens that offer a teacher in a
/// dropdown need all of them; the management list pages through them.
final teachersProvider = FutureProvider<List<TeacherProfile>>((ref) async {
  final repository = ref.watch(adminRepositoryProvider);
  final teachers = <TeacherProfile>[];
  String? cursor;
  for (var page = 0; page < 200; page++) {
    final result = await repository.getTeachers(cursor: cursor);
    teachers.addAll(result.teachers);
    cursor = result.cursor;
    if (!result.hasMore) break;
  }
  return teachers;
});

/// The management list: a page at a time.
class TeacherListNotifier extends AsyncNotifier<TeacherListState> {
  String? _cursor;

  @override
  Future<TeacherListState> build() async {
    _cursor = null;
    final page = await ref.watch(adminRepositoryProvider).getTeachers();
    _cursor = page.cursor;
    return TeacherListState(teachers: page.teachers, hasMore: page.hasMore);
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null || !current.hasMore || current.loadingMore) return;
    state = AsyncData(
      TeacherListState(
        teachers: current.teachers,
        hasMore: current.hasMore,
        loadingMore: true,
      ),
    );
    try {
      final page = await ref
          .read(adminRepositoryProvider)
          .getTeachers(cursor: _cursor);
      _cursor = page.cursor;
      state = AsyncData(
        TeacherListState(
          teachers: [...current.teachers, ...page.teachers],
          hasMore: page.hasMore,
        ),
      );
    } on AppFailure {
      state = AsyncData(
        TeacherListState(teachers: current.teachers, hasMore: current.hasMore),
      );
    }
  }
}

final teacherPagesProvider =
    AsyncNotifierProvider<TeacherListNotifier, TeacherListState>(
      TeacherListNotifier.new,
    );

final packagesProvider = FutureProvider<List<SubscriptionPackage>>(
  (ref) => ref.watch(adminRepositoryProvider).getPackages(),
);
