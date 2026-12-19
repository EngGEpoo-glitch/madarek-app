import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/data/paged_result.dart';
import 'package:madarek/core/providers/lecture_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/features/lecture/domain/lecture_page.dart';
import 'package:madarek/features/lecture/domain/repositories/lecture_repository.dart';
import 'package:madarek/features/questions/domain/models/student_question.dart';
import 'package:madarek/features/questions/domain/repositories/questions_repository.dart';
import 'package:madarek/features/questions/presentation/providers/questions_providers.dart';
import 'package:madarek/shared/models/lecture.dart';
import 'package:madarek/core/error/failures.dart';

Lecture _lecture(int sequence) => Lecture(
  id: 'lecture-${sequence.toString().padLeft(2, '0')}',
  title: 'محاضرة $sequence',
  teacherId: 'teacher-1',
  grade: 3,
  sequence: sequence,
  videoUrl: '',
);

/// A repository that pages over a fixed list, the way the real one does: one
/// more than the page, and a cursor that is the last item shown.
class _PagedLectures implements LectureRepository {
  _PagedLectures(this.all);

  final List<Lecture> all;
  int calls = 0;

  @override
  Future<AppResult<List<Lecture>>> getLectures() async =>
      AppSuccess(List.unmodifiable(all));

  @override
  Future<AppResult<void>> updateLectureTitle({
    required String lectureId,
    required String title,
  }) async => const AppSuccess(null);

  @override
  Future<AppResult<LecturePage>> getLecturePage({
    Lecture? after,
    int limit = 20,
  }) async {
    calls++;
    final start = after == null
        ? 0
        : all.indexWhere((lecture) => lecture.id == after.id) + 1;
    final rest = all.skip(start).toList();
    return AppSuccess(LecturePage.from(rest.take(limit + 1).toList(), limit));
  }
}

class _PagedQuestions implements QuestionsRepository {
  _PagedQuestions(this.all);

  final List<StudentQuestion> all;
  int calls = 0;

  @override
  Future<List<StudentQuestion>> teacherQuestions() async => all;

  @override
  Future<PagedResult<StudentQuestion>> teacherQuestionsPage({
    StudentQuestion? after,
    int limit = 20,
  }) async {
    calls++;
    final start = after == null
        ? 0
        : all.indexWhere((question) => question.id == after.id) + 1;
    final rest = all.skip(start).toList();
    return pageOf<StudentQuestion>(rest.take(limit + 1).toList(), limit);
  }

  @override
  Future<void> answer(String questionId, String answer) async {}
}

void main() {
  test('the lecture list loads a page, then appends the next one', () async {
    final repository = _PagedLectures([for (var i = 1; i <= 25; i++) _lecture(i)]);
    final container = ProviderContainer(
      overrides: [lectureRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    final first = await container.read(lectureListProvider.future);
    expect(first.items, hasLength(20));
    expect(first.hasMore, isTrue);

    await container.read(lectureListProvider.notifier).loadMore();
    final second = container.read(lectureListProvider).asData!.value;
    expect(second.items, hasLength(25));
    expect(second.hasMore, isFalse);
    expect(second.items.last.sequence, 25);

    // Nothing left to ask for: the button disappears and the repository is not
    // called again.
    final before = repository.calls;
    await container.read(lectureListProvider.notifier).loadMore();
    expect(repository.calls, before);
  });

  test('a failed next page keeps the page already on screen', () async {
    final repository = _FailingSecondPage([for (var i = 1; i <= 25; i++) _lecture(i)]);
    final container = ProviderContainer(
      overrides: [lectureRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    final first = await container.read(lectureListProvider.future);
    expect(first.items, hasLength(20));
    await container.read(lectureListProvider.notifier).loadMore();
    final after = container.read(lectureListProvider).asData!.value;
    expect(after.items, hasLength(20), reason: 'the list must not empty itself');
  });

  test('the questions inbox pages the same way', () async {
    StudentQuestion question(int index) => StudentQuestion(
      id: 'q-${index.toString().padLeft(2, '0')}',
      lectureId: 'lecture-1',
      studentId: 'student-1',
      message: 'سؤال $index',
      status: index.isEven ? 'open' : 'answered',
    );
    final repository = _PagedQuestions([for (var i = 1; i <= 23; i++) question(i)]);
    final container = ProviderContainer(
      overrides: [questionsRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    final first = await container.read(teacherQuestionPageProvider.future);
    expect(first.items, hasLength(20));
    expect(first.hasMore, isTrue);

    await container.read(teacherQuestionPageProvider.notifier).loadMore();
    final second = container.read(teacherQuestionPageProvider).asData!.value;
    expect(second.items, hasLength(23));
    expect(second.hasMore, isFalse);
  });
}

/// The first page arrives, the second one fails.
class _FailingSecondPage extends _PagedLectures {
  _FailingSecondPage(super.all);

  @override
  Future<AppResult<LecturePage>> getLecturePage({
    Lecture? after,
    int limit = 20,
  }) async {
    if (after != null) {
      return const AppError(AppFailure('انقطع الاتصال.'));
    }
    return super.getLecturePage(limit: limit);
  }
}
