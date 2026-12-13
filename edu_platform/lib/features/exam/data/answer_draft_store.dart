import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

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

abstract class AnswerDraftStore {
  Future<QuizAnswerDraft?> read(String quizId);
  Future<void> save(QuizAnswerDraft draft);
  Future<void> clear(String quizId);
}

/// One small JSON file per assessment under the app's own documents directory.
class FileAnswerDraftStore implements AnswerDraftStore {
  FileAnswerDraftStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _directory;

  Future<File> _fileFor(String quizId) async {
    final safe = quizId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final root = await _directory();
    final directory = Directory('${root.path}/exam_drafts');
    if (!await directory.exists()) await directory.create(recursive: true);
    return File('${directory.path}/$safe.json');
  }

  @override
  Future<QuizAnswerDraft?> read(String quizId) async {
    try {
      final file = await _fileFor(quizId);
      if (!await file.exists()) return null;
      final draft = QuizAnswerDraft.fromJson(jsonDecode(await file.readAsString()));
      return draft?.quizId == quizId ? draft : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(QuizAnswerDraft draft) async {
    try {
      final file = await _fileFor(draft.quizId);
      await file.writeAsString(jsonEncode(draft.toJson()), flush: true);
    } catch (_) {
      // Losing a draft is bad, but it must not stop the student answering.
    }
  }

  @override
  Future<void> clear(String quizId) async {
    try {
      final file = await _fileFor(quizId);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // A draft that outlives its hand-in is cleared on the next opening.
    }
  }
}

/// Used by tests and by the mock flows: keeps the drafts in memory.
class InMemoryAnswerDraftStore implements AnswerDraftStore {
  final _drafts = <String, QuizAnswerDraft>{};

  @override
  Future<QuizAnswerDraft?> read(String quizId) async => _drafts[quizId];

  @override
  Future<void> save(QuizAnswerDraft draft) async {
    _drafts[draft.quizId] = draft;
  }

  @override
  Future<void> clear(String quizId) async {
    _drafts.remove(quizId);
  }
}

final answerDraftStoreProvider = Provider<AnswerDraftStore>(
  (ref) => FileAnswerDraftStore(),
);
