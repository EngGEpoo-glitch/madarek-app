import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/error/failures.dart';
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

/// The students the reports screen is showing: the pages read so far, and
/// whether another one is waiting.
class TeacherStudentsState {
  const TeacherStudentsState({
    required this.students,
    this.archivedStudents = const [],
    required this.hasMore,
    this.loadingMore = false,
  });

  /// Active students only: reports and attendance read this list.
  final List<ParentReportStudent> students;

  /// Archived students from the same pages already read, for the teacher's
  /// restore list. Never fed to reports or attendance.
  final List<ParentReportStudent> archivedStudents;
  final bool hasMore;
  final bool loadingMore;
}

/// The teacher's students, a page at a time.
///
/// A class can hold hundreds of students, so the screen opens with the first
/// page and asks for the next one when the teacher reaches the end of what is
/// loaded. Nothing is read twice: the cursor is the last document handed out.
class TeacherStudentsNotifier extends AsyncNotifier<TeacherStudentsState> {
  String? _cursor;

  @override
  Future<TeacherStudentsState> build() async {
    _cursor = null;
    final page = await ref
        .watch(parentReportsRepositoryProvider)
        .getTeacherStudents();
    _cursor = page.cursor;
    return TeacherStudentsState(
      students: page.students,
      archivedStudents: page.archivedStudents,
      hasMore: page.hasMore,
    );
  }

  /// Reads the next page and adds it to what is already on screen.
  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null || !current.hasMore || current.loadingMore) return;
    state = AsyncData(
      TeacherStudentsState(
        students: current.students,
        archivedStudents: current.archivedStudents,
        hasMore: current.hasMore,
        loadingMore: true,
      ),
    );
    try {
      final page = await ref
          .read(parentReportsRepositoryProvider)
          .getTeacherStudents(cursor: _cursor);
      _cursor = page.cursor;
      state = AsyncData(
        TeacherStudentsState(
          students: [...current.students, ...page.students],
          archivedStudents: [
            ...current.archivedStudents,
            ...page.archivedStudents,
          ],
          hasMore: page.hasMore,
        ),
      );
    } on AppFailure {
      // The page stays as it was; the button is there to try again.
      state = AsyncData(
        TeacherStudentsState(
          students: current.students,
          archivedStudents: current.archivedStudents,
          hasMore: current.hasMore,
        ),
      );
    }
  }
}

/// Every active student of this teacher, read page by page.
///
/// The screens that pick a student out of the whole list still get all of them;
/// the reports screen reads the same collection one page at a time through
/// [teacherStudentPagesProvider].
final teacherStudentsProvider = FutureProvider<List<ParentReportStudent>>((
  ref,
) async {
  final repository = ref.watch(parentReportsRepositoryProvider);
  final students = <ParentReportStudent>[];
  String? cursor;
  for (var page = 0; page < 200; page++) {
    final result = await repository.getTeacherStudents(cursor: cursor);
    students.addAll(result.students);
    cursor = result.cursor;
    if (!result.hasMore) break;
  }
  return students;
});

/// The reports screen's view: the pages read so far and whether another one is
/// waiting.
final teacherStudentPagesProvider =
    AsyncNotifierProvider<TeacherStudentsNotifier, TeacherStudentsState>(
      TeacherStudentsNotifier.new,
    );

/// Opens a link outside the app. Injected so tests can check the exact link
/// without a platform channel.
final externalLauncherProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);
