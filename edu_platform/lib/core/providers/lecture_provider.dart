import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/lecture.dart';
import 'repository_providers.dart';

final lecturesProvider = FutureProvider<List<Lecture>>((ref) async {
  final result = await ref.watch(lectureRepositoryProvider).getLectures();
  return result.fold(
    onSuccess: (lectures) => lectures,
    onFailure: (failure) => throw failure,
  );
});
