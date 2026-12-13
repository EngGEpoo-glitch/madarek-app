import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/providers/auth_provider.dart';

/// The answers a student has written so far, kept on the phone.
///
/// An assessment is solved on a phone that can ring, lose the network, run out
/// of battery or be closed by the student. The answers are the student's work,
/// so they are written down as they are typed and removed only once the server
/// has the hand-in. The attempt id travels with them: reopening the screen
/// continues the same attempt, so a hand-in after the reopening still writes one
/// submission and not two.
class QuizAnswerDraft {
  const QuizAnswerDraft({
    required this.quizId,
    required this.attemptId,
    required this.answers,
    required this.savedAt,
  });

  final String quizId;
  final String attemptId;
  final Map<String, String> answers;
  final DateTime savedAt;

  Map<String, dynamic> toJson() => {
    'quizId': quizId,
    'attemptId': attemptId,
    'answers': answers,
    'savedAt': savedAt.toIso8601String(),
  };

  /// A draft read from disk, or null when the file does not hold one. A draft
  /// that cannot be read is the same as no draft: it must never keep a student
  /// out of the assessment.
  static QuizAnswerDraft? fromJson(Object? json) {
    if (json is! Map) return null;
    final quizId = json['quizId'];
    final attemptId = json['attemptId'];
    final answers = json['answers'];
    final savedAt = DateTime.tryParse('${json['savedAt'] ?? ''}');
    if (quizId is! String || attemptId is! String || answers is! Map) {
      return null;
    }
    if (quizId.isEmpty || attemptId.isEmpty || savedAt == null) return null;
    return QuizAnswerDraft(
      quizId: quizId,
      attemptId: attemptId,
      answers: {
        for (final entry in answers.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      },
      savedAt: savedAt,
    );
  }
}

/// Drafts are kept per account, never per device: a phone can be shared, and a
/// student must never open the screen and find somebody else's answers.
abstract class AnswerDraftStore {
  Future<QuizAnswerDraft?> read({required String owner, required String quizId});
  Future<void> save({required String owner, required QuizAnswerDraft draft});
  Future<void> clear({required String owner, required String quizId});
}

/// One small JSON file per assessment under the app's own documents directory.
class FileAnswerDraftStore implements AnswerDraftStore {
  FileAnswerDraftStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _directory;

  Future<File> _fileFor(String owner, String quizId) async {
    final safeOwner = owner.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final safe = quizId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final root = await _directory();
    final directory = Directory('${root.path}/exam_drafts');
    if (!await directory.exists()) await directory.create(recursive: true);
    return File('${directory.path}/${safeOwner}_$safe.json');
  }

  @override
  Future<QuizAnswerDraft?> read({
    required String owner,
    required String quizId,
  }) async {
    if (owner.isEmpty) return null;
    try {
      final file = await _fileFor(owner, quizId);
      if (!await file.exists()) return null;
      final draft = QuizAnswerDraft.fromJson(jsonDecode(await file.readAsString()));
      return draft?.quizId == quizId ? draft : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save({
    required String owner,
    required QuizAnswerDraft draft,
  }) async {
    if (owner.isEmpty) return;
    try {
      final file = await _fileFor(owner, draft.quizId);
      await file.writeAsString(jsonEncode(draft.toJson()), flush: true);
    } catch (_) {
      // Losing a draft is bad, but it must not stop the student answering.
    }
  }

  @override
  Future<void> clear({required String owner, required String quizId}) async {
    if (owner.isEmpty) return;
    try {
      final file = await _fileFor(owner, quizId);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // A draft that outlives its hand-in is cleared on the next opening.
    }
  }
}

/// Used by tests and by the mock flows: keeps the drafts in memory.
class InMemoryAnswerDraftStore implements AnswerDraftStore {
  final _drafts = <String, QuizAnswerDraft>{};

  static String _key(String owner, String quizId) => '$owner/$quizId';

  @override
  Future<QuizAnswerDraft?> read({
    required String owner,
    required String quizId,
  }) async => _drafts[_key(owner, quizId)];

  @override
  Future<void> save({
    required String owner,
    required QuizAnswerDraft draft,
  }) async {
    _drafts[_key(owner, draft.quizId)] = draft;
  }

  @override
  Future<void> clear({required String owner, required String quizId}) async {
    _drafts.remove(_key(owner, quizId));
  }
}

/// Whose drafts these are. It is the signed-in account, and an empty value
/// means no draft is read or written at all.
final draftOwnerProvider = Provider<String>((ref) {
  final user = ref.watch(authStateProvider).value;
  return user?.id ?? '';
});

final answerDraftStoreProvider = Provider<AnswerDraftStore>(
  (ref) => FileAnswerDraftStore(),
);
