import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/error/failures.dart';
import 'package:madarek/features/lecture/domain/lecture_page.dart';
import 'package:madarek/features/lecture/domain/lecture_title.dart';
import 'package:madarek/features/lecture/domain/repositories/lecture_repository.dart';
import 'package:madarek/features/lecture/presentation/widgets/edit_lecture_title.dart';
import 'package:madarek/shared/models/lecture.dart';

/// Records what the dialog asked to save, and answers however the test wants.
class _FakeLectureRepository implements LectureRepository {
  _FakeLectureRepository({this.failure});

  final AppFailure? failure;
  final calls = <({String lectureId, String title})>[];

  @override
  Future<AppResult<List<Lecture>>> getLectures() async => const AppSuccess([]);

  @override
  Future<AppResult<LecturePage>> getLecturePage({
    Lecture? after,
    int limit = 20,
  }) async => AppSuccess(LecturePage.from(const [], limit));

  @override
  Future<AppResult<void>> updateLectureTitle({
    required String lectureId,
    required String title,
  }) async {
    calls.add((lectureId: lectureId, title: title));
    final failure = this.failure;
    if (failure != null) return AppError(failure);
    return const AppSuccess(null);
  }
}

const _lecture = Lecture(
  id: 'lecture-1',
  title: 'محاضرة قديمة',
  teacherId: 'teacher-1',
  grade: 3,
  sequence: 1,
  videoUrl: '',
);

Future<void> _open(WidgetTester tester, _FakeLectureRepository repository) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () =>
                    showEditLectureTitleDialog(
                      context,
                      lecture: _lecture,
                      repository: repository,
                    ),
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('افتح'));
  await tester.pumpAndSettle();
}

void main() {
  group('the title the teacher types', () {
    test('an empty title is refused with a reason, not saved', () {
      expect(lectureTitleRefusal('   '), isNotNull);
      expect(lectureTitleRefusal(''), isNotNull);
      expect(lectureTitleRefusal(null), isNotNull);
    });

    test('a normal title passes, and the bounds match the rules', () {
      expect(lectureTitleRefusal('محاضرة ٣'), isNull);
      expect(lectureTitleRefusal('ا' * 200), isNull);
      expect(lectureTitleRefusal('ا' * 201), isNotNull);
    });
  });

  group('the edit dialog', () {
    testWidgets('saves the trimmed title and closes', (tester) async {
      final repository = _FakeLectureRepository();
      await _open(tester, repository);

      await tester.enterText(
        find.byKey(const Key('edit-lecture-title-field')),
        '  محاضرة ٣ المعدلة  ',
      );
      await tester.tap(find.byKey(const Key('edit-lecture-title-save')));
      await tester.pumpAndSettle();

      expect(repository.calls, hasLength(1));
      expect(repository.calls.single.lectureId, 'lecture-1');
      expect(repository.calls.single.title, 'محاضرة ٣ المعدلة');
      expect(find.byKey(const Key('edit-lecture-title')), findsNothing);
    });

    testWidgets('an empty title never reaches the repository', (tester) async {
      final repository = _FakeLectureRepository();
      await _open(tester, repository);

      await tester.enterText(
        find.byKey(const Key('edit-lecture-title-field')),
        '   ',
      );
      await tester.tap(find.byKey(const Key('edit-lecture-title-save')));
      await tester.pumpAndSettle();

      expect(repository.calls, isEmpty);
      expect(find.byKey(const Key('edit-lecture-title')), findsOneWidget);
      expect(find.text('عنوان المحاضرة مينفعش يبقى فاضي.'), findsOneWidget);
    });

    testWidgets('a refusal from the server keeps the dialog open with the reason', (
      tester,
    ) async {
      final repository = _FakeLectureRepository(
        failure: const AppFailure('مش مسموح تعدّل المحاضرة دي.'),
      );
      await _open(tester, repository);

      await tester.enterText(
        find.byKey(const Key('edit-lecture-title-field')),
        'عنوان جديد',
      );
      await tester.tap(find.byKey(const Key('edit-lecture-title-save')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('edit-lecture-title')), findsOneWidget);
      expect(find.text('مش مسموح تعدّل المحاضرة دي.'), findsOneWidget);
    });
  });
}
