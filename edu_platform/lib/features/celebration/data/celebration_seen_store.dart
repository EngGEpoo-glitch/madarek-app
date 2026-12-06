import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Remembers which results the student has already been celebrated for, so a
/// full mark is celebrated once rather than every time the results open.
abstract interface class CelebrationSeenStore {
  Future<Set<String>> seenIds();

  Future<void> markSeen(String resultId);
}

/// Keeps the celebrated ids in the app's own support directory.
///
/// It is a plain JSON file next to the app's other files: no new dependency, no
/// Firestore write, and nothing a student could gain by editing it.
class FileCelebrationSeenStore implements CelebrationSeenStore {
  FileCelebrationSeenStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;

  /// Only the newest ids are kept; the list exists to answer "was this one
  /// already celebrated", not to be a history.
  static const maxRemembered = 200;

  Future<File> _file() async {
    final directory = await _directory();
    return File('${directory.path}/celebrated_results.json');
  }

  @override
  Future<Set<String>> seenIds() async {
    try {
      final file = await _file();
      if (!file.existsSync()) return <String>{};
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return <String>{};
      return decoded.whereType<String>().toSet();
    } on Object {
      // A half-written or hand-edited file must not stop the results screen
      // from opening; the worst case is one celebration too many.
      return <String>{};
    }
  }

  @override
  Future<void> markSeen(String resultId) async {
    try {
      final ids = (await seenIds()).toList()..add(resultId);
      final kept = ids.length <= maxRemembered
          ? ids
          : ids.sublist(ids.length - maxRemembered);
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(kept));
    } on Object {
      // Failing to remember is not worth an error on a screen that is only
      // showing grades.
    }
  }
}

/// In-memory store for tests and mock mode.
class MemoryCelebrationSeenStore implements CelebrationSeenStore {
  MemoryCelebrationSeenStore({Set<String>? seen}) : _ids = {...?seen};

  final Set<String> _ids;

  @override
  Future<Set<String>> seenIds() async => {..._ids};

  @override
  Future<void> markSeen(String resultId) async => _ids.add(resultId);
}
