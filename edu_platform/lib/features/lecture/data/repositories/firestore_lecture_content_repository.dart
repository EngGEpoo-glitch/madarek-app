import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/error/failures.dart';
import '../../../../shared/models/app_user.dart';
import '../../../../shared/models/lecture.dart';
import '../../../../shared/models/lecture_file.dart';
import '../../../../shared/models/lecture_progress.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../../../../shared/models/quiz_result.dart';
import '../../domain/lecture_gate.dart';
import '../../domain/watch_progress.dart';
import '../../domain/repositories/lecture_content_repository.dart';
import '../../../../core/data/user_profile_cache.dart';

/// The three ways a hand-in can end. See [_handIn].
enum HandInOutcome { confirmed, unconfirmed, failed }

class FirestoreLectureContentRepository implements LectureContentRepository {
  FirestoreLectureContentRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  Future<List<int>> getAllowedGradesForTeacher() async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');

    try {
      final snapshot = await _firestore
          .collection('teachers')
          .doc(user.uid)
          .get();
      final grades =
          (snapshot.data()?['allowedGrades'] as List<dynamic>? ?? [])
              .whereType<num>()
              .map((grade) => grade.toInt())
              .where((grade) => grade >= 1 && grade <= 12)
              .toSet()
              .toList()
            ..sort();
      return grades;
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل الصفوف المسموحة.');
    }
  }

  @override
  Future<Lecture> createLecture({
    required String title,
    required int grade,
  }) async {
    final user = _auth.currentUser;
    final normalizedTitle = title.trim();
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');
    if (normalizedTitle.isEmpty || grade < 1 || grade > 12) {
      throw const AppFailure('أدخل عنوانًا وصفًا دراسيًا صحيحًا.');
    }

    try {
      final reference = _firestore.collection('lectures').doc();
      final existingLectures = await _firestore
          .collection('lectures')
          .where('teacherId', isEqualTo: user.uid)
          .get();
      final sameGrade =
          existingLectures.docs
              .where((document) => document.data()['grade'] == grade)
              .toList()
            ..sort((left, right) {
              final leftAt = left.data()['createdAt'];
              final rightAt = right.data()['createdAt'];
              final leftDate = leftAt is Timestamp
                  ? leftAt.toDate()
                  : DateTime.fromMillisecondsSinceEpoch(0);
              final rightDate = rightAt is Timestamp
                  ? rightAt.toDate()
                  : DateTime.fromMillisecondsSinceEpoch(0);
              return leftDate.compareTo(rightDate);
            });
      final previousLectureId = sameGrade.isEmpty ? null : sameGrade.last.id;
      final sequence = sameGrade.length + 1;
      final createdAt = DateTime.now();
      await reference.set({
        'title': normalizedTitle,
        'teacherId': user.uid,
        'grade': grade,
        'sequence': sequence,
        'previousLectureId': previousLectureId,
        'videoUrl': '',
        'createdAt': FieldValue.serverTimestamp(),
      });
      return Lecture(
        id: reference.id,
        title: normalizedTitle,
        teacherId: user.uid,
        grade: grade,
        sequence: sequence,
        previousLectureId: previousLectureId,
        createdAt: createdAt,
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر إنشاء المحاضرة.');
    }
  }

  @override
  Future<Lecture> getLecture(String lectureId) async {
    try {
      final snapshot = await _firestore
          .collection('lectures')
          .doc(lectureId)
          .get();
      final data = snapshot.data();
      if (data == null) throw const AppFailure('المحاضرة غير موجودة.');
      return _lectureFromData(lectureId, data);
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل المحاضرة.');
    } on FormatException catch (error) {
      throw AppFailure(error.message);
    }
  }

  @override
  Future<void> saveVideoUrl(String lectureId, String videoUrl) async {
    final normalizedUrl = _checkedVideoUrl(videoUrl);

    try {
      await _firestore.collection('lectures').doc(lectureId).update({
        'videoUrl': normalizedUrl,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر حفظ رابط الفيديو.');
    }
  }

  /// An empty link clears the video; anything else must be a full https
  /// link, which is also all the rules accept.
  String _checkedVideoUrl(String videoUrl) {
    final normalizedUrl = videoUrl.trim();
    if (normalizedUrl.isEmpty) return '';
    final uri = Uri.tryParse(normalizedUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const AppFailure('أدخل رابط فيديو صالحًا يبدأ بـ https://');
    }
    return normalizedUrl;
  }

  @override
  Future<void> updateLecture({
    required String lectureId,
    required String title,
    required String videoUrl,
  }) async {
    final user = _auth.currentUser;
    final normalizedTitle = title.trim();
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');
    if (normalizedTitle.isEmpty || normalizedTitle.length > 200) {
      throw const AppFailure('أدخل عنوان محاضرة صحيحًا.');
    }
    final normalizedUrl = _checkedVideoUrl(videoUrl);
    try {
      // The rules already refuse anybody but the owning teacher; checking
      // here too turns a bare permission error into a sentence.
      final lecture = await getLecture(lectureId);
      if (lecture.teacherId != user.uid) {
        throw const AppFailure('المحاضرة دي مش بتاعتك، فمش هتقدر تعدّلها.');
      }
      // Title and video only. The grade, the sequence and the chain stay
      // exactly as they are, so no student, gate or progress record moves.
      await _firestore.collection('lectures').doc(lectureId).update({
        'title': normalizedTitle,
        'videoUrl': normalizedUrl,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر حفظ تعديل المحاضرة.');
    }
  }

  /// Whether the teacher can upload files to Storage from this build.
  ///

  @override
  Future<void> addFileLink({
    required String lectureId,
    required String name,
    required String url,
  }) async {
    final (trimmedName, trimmedUrl) = _checkedFileLink(name, url);
    try {
      await _firestore
          .collection('lectures')
          .doc(lectureId)
          .collection('files')
          .add({
            'name': trimmedName,
            'url': trimmedUrl,
            'createdAt': FieldValue.serverTimestamp(),
          });
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر حفظ اللينك.');
    }
  }

  (String, String) _checkedFileLink(String name, String url) {
    final trimmedName = name.trim();
    final trimmedUrl = url.trim();
    if (trimmedName.isEmpty || trimmedName.length > 200) {
      throw const AppFailure('اكتب اسم الملف.');
    }
    final parsed = Uri.tryParse(trimmedUrl);
    if (parsed == null || parsed.scheme != 'https' || !parsed.hasAuthority) {
      throw const AppFailure('اللينك لازم يبدأ بـ https ويكون رابط كامل.');
    }
    return (trimmedName, trimmedUrl);
  }

  @override
  Future<void> updateFileLink({
    required String lectureId,
    required String fileId,
    required String name,
    required String url,
  }) async {
    final (trimmedName, trimmedUrl) = _checkedFileLink(name, url);
    try {
      // Name and link only; createdAt stays, and the rules refuse anybody
      // but the teacher who owns the lecture.
      await _firestore
          .collection('lectures')
          .doc(lectureId)
          .collection('files')
          .doc(fileId)
          .update({'name': trimmedName, 'url': trimmedUrl});
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر حفظ تعديل اللينك.');
    }
  }

  @override
  Future<void> deleteFileLink({
    required String lectureId,
    required String fileId,
  }) async {
    try {
      await _firestore
          .collection('lectures')
          .doc(lectureId)
          .collection('files')
          .doc(fileId)
          .delete();
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر حذف اللينك.');
    }
  }

  @override
  Future<List<LectureFile>> getFiles(String lectureId) async {
    try {
      final snapshot = await _firestore
          .collection('lectures')
          .doc(lectureId)
          .collection('files')
          .get();
      return snapshot.docs
          .map((document) {
            final data = document.data();
            return LectureFile(
              id: document.id,
              name: data['name'] as String? ?? 'ملف PDF',
              size: (data['size'] as num?)?.toInt() ?? 0,
              url: data['url'] as String?,
            );
          })
          .toList(growable: false);
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل ملفات المحاضرة.');
    }
  }

  @override
  Future<List<LectureQuiz>> getQuizzes(String lectureId) async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');

    try {
      final roleData = await userProfileCache.profileFor(_firestore, user.uid);
      final role = userRoleFromString(roleData['role'] as String?);
      Query<Map<String, dynamic>> query = _firestore
          .collection('quizzes')
          .where('lectureId', isEqualTo: lectureId);

      if (role == UserRole.teacher) {
        query = query.where('teacherId', isEqualTo: user.uid);
      } else if (role == UserRole.student) {
        final studentId = roleData['studentId'];
        if (studentId is! String || studentId.isEmpty) return const [];
        final studentData =
            (await _firestore.collection('students').doc(studentId).get())
                .data();
        final teacherId = studentData?['teacherId'];
        final grade = studentData?['grade'];
        if (teacherId is! String || grade is! num) return const [];
        query = query
            .where('teacherId', isEqualTo: teacherId)
            .where('grade', isEqualTo: grade.toInt());
      } else {
        return const [];
      }

      final snapshot = await query.get();
      return snapshot.docs
          .map((document) {
            final data = document.data();
            return LectureQuiz(
              id: document.id,
              lectureId: data['lectureId'] as String? ?? lectureId,
              teacherId: data['teacherId'] as String? ?? '',
              title: data['title'] as String? ?? '',
              type: quizTypeFromString(data['type'] as String?),
              timeLimitMinutes:
                  (data['timeLimitMinutes'] as num?)?.toInt() ?? 0,
              randomizeQuestions: data['randomizeQuestions'] == true,
              totalScore: (data['totalScore'] as num?)?.toInt() ?? 0,
              questions: _parseQuestions(data['questions']),
              locked: data['locked'] == true,
              version: (data['version'] as num?)?.toInt() ?? 1,
              perQuestionSeconds: (data['perQuestionSeconds'] as num?)?.toInt(),
              dueAt: data['dueAt'] is Timestamp
                  ? (data['dueAt'] as Timestamp).toDate()
                  : null,
              maxAttempts: (data['maxAttempts'] as num?)?.toInt(),
              preventBack: data['preventBack'] as bool?,
            );
          })
          .toList(growable: false);
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل اختبارات المحاضرة.');
    }
  }

  @override
  Future<LectureQuiz> getQuiz(String quizId) async {
    try {
      final snapshot = await _firestore.collection('quizzes').doc(quizId).get();
      final data = snapshot.data();
      if (data == null) throw const AppFailure('الاختبار غير موجود.');
      return LectureQuiz(
        id: snapshot.id,
        lectureId: data['lectureId'] as String? ?? '',
        teacherId: data['teacherId'] as String? ?? '',
        title: data['title'] as String? ?? '',
        type: quizTypeFromString(data['type'] as String?),
        timeLimitMinutes: (data['timeLimitMinutes'] as num?)?.toInt() ?? 0,
        randomizeQuestions: data['randomizeQuestions'] == true,
        totalScore: (data['totalScore'] as num?)?.toInt() ?? 0,
        questions: _parseQuestions(data['questions']),
        locked: data['locked'] == true,
        version: (data['version'] as num?)?.toInt() ?? 1,
        perQuestionSeconds: (data['perQuestionSeconds'] as num?)?.toInt(),
        dueAt: data['dueAt'] is Timestamp
            ? (data['dueAt'] as Timestamp).toDate()
            : null,
        maxAttempts: (data['maxAttempts'] as num?)?.toInt(),
        preventBack: data['preventBack'] as bool?,
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل الاختبار.');
    }
  }

  @override
  Future<LectureQuiz> createQuiz({
    required String lectureId,
    required String title,
    required QuizType type,
    required int timeLimitMinutes,
    required bool randomizeQuestions,
    required List<QuizQuestion> questions,
    int? perQuestionSeconds,
    DateTime? dueAt,
    int? maxAttempts,
    bool? preventBack,
  }) async {
    final user = _auth.currentUser;
    final normalizedTitle = title.trim();
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');
    final totalScore = _checkedQuizTotal(
      title: normalizedTitle,
      timeLimitMinutes: timeLimitMinutes,
      questions: questions,
    );
    _checkedTypeFields(
      type: type,
      perQuestionSeconds: perQuestionSeconds,
      dueAt: dueAt,
      maxAttempts: maxAttempts,
    );

    try {
      final lecture = await getLecture(lectureId);
      if (lecture.teacherId != user.uid) {
        throw const AppFailure('لا تملك صلاحية إضافة اختبار لهذه المحاضرة.');
      }
      final reference = _firestore.collection('quizzes').doc();
      // الكويزات التدريبية تُصحَّح على الجهاز ويعرض للطالب درجته فورًا، لذلك
      // تبقى إجاباتها داخل مستند الاختبار. أما الامتحانات والواجبات فإجاباتها
      // تُحفظ في مجموعة فرعية لا يقرأها إلا المدرس صاحب الاختبار، ويصححها هو.
      final isPractice = type == QuizType.quiz;
      final batch = _firestore.batch()
        ..set(reference, {
          'lectureId': lectureId,
          'teacherId': user.uid,
          'grade': lecture.grade,
          'title': normalizedTitle,
          'type': type.value,
          'timeLimitMinutes': timeLimitMinutes,
          'randomizeQuestions': randomizeQuestions,
          'totalScore': totalScore,
          'questions': questions
              .map(
                (question) =>
                    isPractice ? question.toJson() : question.toPublicJson(),
              )
              .toList(),
          'version': 1,
          // Only the field that belongs to this type is written; the
          // rules refuse the others, so a quiz can never carry a deadline
          // and homework can never carry a per-question clock.
          if (type == QuizType.quiz && perQuestionSeconds != null)
            'perQuestionSeconds': perQuestionSeconds,
          if (type == QuizType.homework && dueAt != null)
            'dueAt': Timestamp.fromDate(dueAt),
          if (type == QuizType.homework && maxAttempts != null)
            'maxAttempts': maxAttempts,
          if (type == QuizType.exam && preventBack != null)
            'preventBack': preventBack,
          'createdAt': FieldValue.serverTimestamp(),
        });
      // The lecture carries the flag so the dashboard and the rules know the
      // next lecture answers to this quiz, not to the video alone.
      batch.update(_firestore.collection('lectures').doc(lectureId), {
        'hasQuiz': true,
        'assessmentTypes': FieldValue.arrayUnion([type.value]),
        // Always moves, so adding a second assessment (quiz + homework +
        // exam on one lecture) is a real write the rules accept even
        // when hasQuiz and the type list already carry the values.
        'lastAssessmentAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (!isPractice) {
        for (final question in questions) {
          batch.set(reference.collection('answerKey').doc(question.id), {
            'answer': question.correctAnswer,
          });
        }
      }
      await batch.commit();
      return LectureQuiz(
        id: reference.id,
        lectureId: lectureId,
        teacherId: user.uid,
        title: normalizedTitle,
        type: type,
        timeLimitMinutes: timeLimitMinutes,
        randomizeQuestions: randomizeQuestions,
        totalScore: totalScore,
        questions: List.unmodifiable(questions),
        perQuestionSeconds: type == QuizType.quiz ? perQuestionSeconds : null,
        dueAt: type == QuizType.homework ? dueAt : null,
        maxAttempts: type == QuizType.homework ? maxAttempts : null,
        preventBack: type == QuizType.exam ? preventBack : null,
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر إنشاء الاختبار.');
    }
  }

  /// The one shape a quiz may be saved in, creating or editing: a title, a
  /// sane clock, and questions whose correct answer is one of their options.
  /// Returns the total the questions add up to.
  int _checkedQuizTotal({
    required String title,
    required int timeLimitMinutes,
    required List<QuizQuestion> questions,
  }) {
    final ids = questions.map((question) => question.id).toSet();
    if (title.isEmpty ||
        title.length > 200 ||
        timeLimitMinutes < 1 ||
        timeLimitMinutes > 600 ||
        questions.isEmpty ||
        questions.length > 100 ||
        ids.length != questions.length ||
        questions.any(
          (question) =>
              question.id.isEmpty ||
              // The text may be empty when an image carries the question,
              // but one of the two must be there, and an image id must be
              // a Drive file id and nothing else.
              (question.text.trim().isEmpty && !question.hasImage) ||
              (question.imageDriveId != null && !question.hasImage) ||
              question.correctAnswer.trim().isEmpty ||
              (question.hint?.trim().length ?? 0) > 500 ||
              question.points < 1 ||
              (question.type == QuizQuestionType.multipleChoice &&
                  (question.options.length < 2 ||
                      !question.options.contains(question.correctAnswer))),
        )) {
      throw const AppFailure('أكمل بيانات الاختبار بصورة صحيحة.');
    }
    return questions.fold<int>(0, (total, question) => total + question.points);
  }

  /// The bounds the rules enforce on each type's own fields, checked here
  /// first so the teacher is told in words instead of by a refusal.
  void _checkedTypeFields({
    required QuizType type,
    int? perQuestionSeconds,
    DateTime? dueAt,
    int? maxAttempts,
  }) {
    final bad =
        (perQuestionSeconds != null &&
            (type != QuizType.quiz ||
                perQuestionSeconds < 5 ||
                perQuestionSeconds > 600)) ||
        (maxAttempts != null &&
            (type != QuizType.homework ||
                maxAttempts < 1 ||
                maxAttempts > 10)) ||
        (dueAt != null && type != QuizType.homework);
    if (bad) throw const AppFailure('راجع إعدادات نوع الاختبار.');
  }

  @override
  Future<QuizForEdit> getQuizForEdit(String quizId) async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');
    try {
      final quiz = await getQuiz(quizId);
      if (quiz.teacherId != user.uid) {
        throw const AppFailure('الاختبار ده مش بتاعك، فمش هتقدر تعدّله.');
      }
      var questions = quiz.questions;
      if (quiz.type != QuizType.quiz) {
        // Exams and homework keep the key where only this teacher reads it;
        // the editor is the one place it comes back into the questions.
        final key = await _firestore
            .collection('quizzes')
            .doc(quizId)
            .collection('answerKey')
            .get();
        final answers = {
          for (final document in key.docs)
            if (document.data()['answer'] is String)
              document.id: document.data()['answer'] as String,
        };
        questions = [
          for (final question in questions)
            answers.containsKey(question.id)
                ? question.withCorrectAnswer(answers[question.id]!)
                : question,
        ];
      }
      // One document is enough to know students have handed this in; the
      // editor warns, it does not count. The teacher constraint is part of
      // the query because the rules prove a list read from its constraints.
      final handedIn = quiz.locked
          ? true
          : (await _firestore
                    .collection('submissions')
                    .where('quizId', isEqualTo: quizId)
                    .where('teacherId', isEqualTo: user.uid)
                    .limit(1)
                    .get())
                .docs
                .isNotEmpty;
      return QuizForEdit(
        quiz: LectureQuiz(
          id: quiz.id,
          lectureId: quiz.lectureId,
          teacherId: quiz.teacherId,
          title: quiz.title,
          type: quiz.type,
          timeLimitMinutes: quiz.timeLimitMinutes,
          randomizeQuestions: quiz.randomizeQuestions,
          totalScore: quiz.totalScore,
          questions: questions,
          locked: quiz.locked,
          version: quiz.version,
          perQuestionSeconds: quiz.perQuestionSeconds,
          dueAt: quiz.dueAt,
          maxAttempts: quiz.maxAttempts,
          preventBack: quiz.preventBack,
        ),
        hasSubmissions: handedIn,
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل الاختبار للتعديل.');
    }
  }

  @override
  Future<LectureQuiz> updateQuiz({
    required String quizId,
    required String title,
    required int timeLimitMinutes,
    required bool randomizeQuestions,
    required List<QuizQuestion> questions,
    int? perQuestionSeconds,
    DateTime? dueAt,
    int? maxAttempts,
    bool? preventBack,
  }) async {
    final user = _auth.currentUser;
    final normalizedTitle = title.trim();
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');
    final totalScore = _checkedQuizTotal(
      title: normalizedTitle,
      timeLimitMinutes: timeLimitMinutes,
      questions: questions,
    );
    try {
      final reference = _firestore.collection('quizzes').doc(quizId);
      final snapshot = await reference.get();
      final data = snapshot.data();
      if (data == null) throw const AppFailure('الاختبار غير موجود.');
      if (data['teacherId'] != user.uid) {
        throw const AppFailure('الاختبار ده مش بتاعك، فمش هتقدر تعدّله.');
      }
      final type = quizTypeFromString(data['type'] as String?);
      final isPractice = type == QuizType.quiz;
      _checkedTypeFields(
        type: type,
        perQuestionSeconds: perQuestionSeconds,
        dueAt: dueAt,
        maxAttempts: maxAttempts,
      );
      final currentVersion = (data['version'] as num?)?.toInt() ?? 1;

      // The answer key as it stands, read before anything moves: it is
      // archived with the old version and diffed against the edit.
      final oldAnswers = <String, String>{};
      if (!isPractice) {
        final key = await reference.collection('answerKey').get();
        for (final document in key.docs) {
          final answer = document.data()['answer'];
          if (answer is String) oldAnswers[document.id] = answer;
        }
      }

      final batch = _firestore.batch();
      // Archive the version being replaced, in the same write as the edit.
      // A student who already handed in answered exactly these questions
      // against exactly this key and total, and grading reads the archive
      // by the version stamped on their submission. Their score and their
      // >70% gate receipt are separate documents this write never touches,
      // so the edit reaches only students who have not handed in yet.
      batch.set(reference.collection('versions').doc('$currentVersion'), {
        'version': currentVersion,
        'title': data['title'] as String? ?? '',
        'type': type.value,
        'timeLimitMinutes': (data['timeLimitMinutes'] as num?)?.toInt() ?? 0,
        'randomizeQuestions': data['randomizeQuestions'] == true,
        'totalScore': (data['totalScore'] as num?)?.toInt() ?? 0,
        'questions': data['questions'] ?? const [],
        'answerKey': oldAnswers,
        if (data['perQuestionSeconds'] != null)
          'perQuestionSeconds': data['perQuestionSeconds'],
        if (data['dueAt'] != null) 'dueAt': data['dueAt'],
        if (data['maxAttempts'] != null) 'maxAttempts': data['maxAttempts'],
        if (data['preventBack'] != null) 'preventBack': data['preventBack'],
        'archivedAt': FieldValue.serverTimestamp(),
      });
      batch.update(reference, {
        'title': normalizedTitle,
        'timeLimitMinutes': timeLimitMinutes,
        'randomizeQuestions': randomizeQuestions,
        'totalScore': totalScore,
        'questions': questions
            .map(
              (question) =>
                  isPractice ? question.toJson() : question.toPublicJson(),
            )
            .toList(),
        'version': currentVersion + 1,
        // The type's own fields move with the edit; clearing one deletes
        // it, which returns the assessment to the old behaviour the
        // missing field means. Fields of other types are never written.
        if (type == QuizType.quiz)
          'perQuestionSeconds': perQuestionSeconds ?? FieldValue.delete(),
        if (type == QuizType.homework)
          'dueAt': dueAt == null
              ? FieldValue.delete()
              : Timestamp.fromDate(dueAt),
        if (type == QuizType.homework)
          'maxAttempts': maxAttempts ?? FieldValue.delete(),
        if (type == QuizType.exam && preventBack != null)
          'preventBack': preventBack,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (!isPractice) {
        final keptIds = questions.map((question) => question.id).toSet();
        for (final question in questions) {
          if (oldAnswers[question.id] != question.correctAnswer) {
            batch.set(reference.collection('answerKey').doc(question.id), {
              'answer': question.correctAnswer,
            });
          }
        }
        for (final removedId in oldAnswers.keys) {
          if (!keptIds.contains(removedId)) {
            batch.delete(reference.collection('answerKey').doc(removedId));
          }
        }
      }
      await batch.commit();
      return LectureQuiz(
        id: quizId,
        lectureId: data['lectureId'] as String? ?? '',
        teacherId: user.uid,
        title: normalizedTitle,
        type: type,
        timeLimitMinutes: timeLimitMinutes,
        randomizeQuestions: randomizeQuestions,
        totalScore: totalScore,
        questions: List.unmodifiable(questions),
        locked: data['locked'] == true,
        version: currentVersion + 1,
        perQuestionSeconds: type == QuizType.quiz ? perQuestionSeconds : null,
        dueAt: type == QuizType.homework ? dueAt : null,
        maxAttempts: type == QuizType.homework ? maxAttempts : null,
        preventBack: type == QuizType.exam
            ? (preventBack ?? data['preventBack'] as bool?)
            : null,
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر حفظ تعديل الاختبار.');
    }
  }

  @override
  Future<QuizSubmissionResult> submitQuiz({
    required String quizId,
    required Map<String, String> answers,
    String? attemptId,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');
    try {
      final userData = await userProfileCache.profileFor(_firestore, user.uid);
      final studentId = userData['studentId'];
      if (userData['role'] != 'student' ||
          studentId is! String ||
          studentId.isEmpty) {
        throw const AppFailure('تسليم الاختبار متاح للطالب فقط.');
      }

      final quiz = await getQuiz(quizId);
      if (quiz.questions.isEmpty) {
        throw const AppFailure('هذا الاختبار لا يحتوي على أسئلة.');
      }

      final isPractice = quiz.type == QuizType.quiz;
      var earnedPoints = 0;
      if (isPractice) {
        for (final question in quiz.questions) {
          final answer = answers[question.id]?.trim() ?? '';
          if (answer.toLowerCase() ==
              question.correctAnswer.trim().toLowerCase()) {
            earnedPoints += question.points;
          }
        }
      }
      final int? score = isPractice ? earnedPoints : null;

      final submissions = _firestore.collection('submissions');
      // Homework may be handed in more than once, up to the attempts the
      // teacher allowed. The hand-in already on record says how many
      // attempts are spent; the rules count the same way, so a modified
      // client cannot spend an attempt it does not have.
      var attemptCount = 1;
      var isRehand = false;
      if (quiz.type == QuizType.homework) {
        final existing = await submissions.doc('${studentId}_${quiz.id}').get();
        if (existing.exists) {
          final spent =
              (existing.data()?['attemptCount'] as num?)?.toInt() ?? 1;
          if (spent >= quiz.effectiveMaxAttempts) {
            throw const AppFailure(
              'خلصت محاولات تسليم الواجب ده، وإجاباتك الأخيرة عند المدرس.',
            );
          }
          attemptCount = spent + 1;
          isRehand = true;
        }
      }
      final data = <String, dynamic>{
        'quizId': quiz.id,
        'lectureId': quiz.lectureId,
        'studentId': studentId,
        'teacherId': quiz.teacherId,
        'answers': answers,
        'totalScore': quiz.totalScore,
        // The version answered and the title as it read then: if the
        // teacher edits the quiz afterwards, this result keeps its own
        // questions (in the archive), total, score and name.
        'quizVersion': quiz.version,
        'quizTitle': quiz.title,
        'score': ?score,
        if (quiz.type == QuizType.homework) 'attemptCount': attemptCount,
        'submittedAt': FieldValue.serverTimestamp(),
      };

      // An exam or a homework is handed in once. Its id carries the student and
      // the quiz, and the rules refuse any other shape and a second document at
      // that id. A practice quiz is marked on the device and may be retaken, so
      // it carries the attempt's own id, which is the same on every retry of
      // that attempt.
      final reference = isPractice
          ? submissions.doc(attemptId)
          : submissions.doc('${studentId}_${quiz.id}');
      // A retake must not take back an unlock already earned.
      var gateAlreadyPassed = false;
      try {
        final receipt = await _firestore
            .collection('students')
            .doc(studentId)
            .collection('quizGates')
            .doc(quiz.lectureId)
            .get();
        gateAlreadyPassed = receipt.data()?['passed'] == true;
      } on FirebaseException {
        gateAlreadyPassed = false;
      }
      final outcome = await _handIn(
        reference: reference,
        data: data,
        studentId: studentId,
        lockQuizId: (!isPractice && !quiz.locked) ? quiz.id : null,
        gateLectureId: quiz.lectureId,
        gateQuizId: quiz.id,
        gateScore: score,
        gateTotalScore: quiz.totalScore,
        gateAlreadyPassed: gateAlreadyPassed,
        isRehand: isRehand,
        expectedAttemptCount: quiz.type == QuizType.homework
            ? attemptCount
            : null,
      );
      switch (outcome) {
        case HandInOutcome.confirmed:
          break;
        case HandInOutcome.unconfirmed:
          throw const UnconfirmedHandIn();
        case HandInOutcome.failed:
          throw const AppFailure('تعذر تسليم الاختبار.');
      }
      return QuizSubmissionResult(
        submissionId: reference.id,
        totalScore: quiz.totalScore,
        score: score,
      );
    } on FirebaseException catch (error) {
      throw AppFailure(_submissionErrorMessage(error));
    }
  }

  /// A refused hand-in is the one case a student must understand: either the
  /// time ran out or the assessment was already handed in. The raw message for
  /// a rules refusal is "Missing or insufficient permissions", which says
  /// nothing to a student.
  String _submissionErrorMessage(FirebaseException error) {
    if (error.code == 'permission-denied') {
      // The rules refuse a hand-in for several different reasons and the
      // refusal itself says none of them. The screen knows whether the clock
      // ran out, so it words the message; here it gets one that promises
      // nothing it cannot back up.
      return 'تعذر قبول التسليم. تحقق من اتصالك وحاول مرة أخرى، '
          'ولو تكرر كلّم مدرسك.';
    }
    return error.message ?? 'تعذر تسليم الاختبار.';
  }

  /// Writes the hand-in and says which of the three things happened.
  ///
  /// The three are not interchangeable. A confirmed hand-in is on the server. A
  /// refused one is not. An unconfirmed one may be either: the reply was lost,
  /// or the network went down before the answer came back. Telling a student
  /// their work failed when it may be saved sends them to redo an exam they
  /// already sat, so the middle case is its own answer.
  ///
  /// The document id is the same on every attempt, so a retry cannot create a
  /// second hand-in, and the check after a refusal is a read of that document.
  Future<HandInOutcome> _handIn({
    required DocumentReference<Map<String, dynamic>> reference,
    required Map<String, dynamic> data,
    required String studentId,
    required String? lockQuizId,
    required String gateLectureId,
    required String gateQuizId,
    required int? gateScore,
    required int gateTotalScore,
    required bool gateAlreadyPassed,
    bool isRehand = false,
    int? expectedAttemptCount,
  }) async {
    final batch = _firestore.batch();
    // A full replace, so a re-handed homework drops the grade the teacher
    // gave the previous attempt: the new answers are ungraded until the
    // teacher grades them.
    batch.set(reference, data);
    if (isRehand) {
      // The gate receipt and the submission counter already stand from
      // the first hand-in; writing them again would either refuse the
      // batch (a kept pass carries no score) or count one hand-in twice.
      try {
        await batch.commit();
        return HandInOutcome.confirmed;
      } on FirebaseException catch (error) {
        // The document is the answer, but only if it is this attempt: the
        // previous hand-in sitting there proves nothing about this one.
        try {
          final existing = await reference.get();
          final landed =
              (existing.data()?['attemptCount'] as num?)?.toInt() ==
              expectedAttemptCount;
          if (landed) return HandInOutcome.confirmed;
          return error.code == 'permission-denied'
              ? HandInOutcome.failed
              : HandInOutcome.unconfirmed;
        } on FirebaseException {
          return error.code == 'permission-denied'
              ? HandInOutcome.failed
              : HandInOutcome.unconfirmed;
        }
      }
    }
    // The gate receipt the next lecture's rules read. It is written in the
    // same batch as the hand-in, and the rules only accept a passed receipt
    // whose score matches that submission and is more than 70%. An exam or
    // homework starts unpassed; the teacher's grading flips it.
    batch.set(
      _firestore
          .collection('students')
          .doc(studentId)
          .collection('quizGates')
          .doc(gateLectureId),
      {
        'studentId': studentId,
        'lectureId': gateLectureId,
        'quizId': gateQuizId,
        'submissionId': reference.id,
        'score': ?gateScore,
        'totalScore': gateTotalScore,
        'passed':
            gateAlreadyPassed ||
            quizPassedGate(score: gateScore, totalScore: gateTotalScore),
        'updatedAt': FieldValue.serverTimestamp(),
      },
    );
    if (lockQuizId != null) {
      batch.update(_firestore.collection('quizzes').doc(lockQuizId), {
        'locked': true,
      });
    }
    // The hand-in counts itself on the student record in the same batch. The
    // delete guard reads that count, because rules cannot ask a collection how
    // many submissions a student has, and a submission marked zero leaves no
    // other trace on the record.
    batch.update(_firestore.collection('students').doc(studentId), {
      'submissionCount': FieldValue.increment(1),
    });
    var refused = false;
    try {
      await batch.commit();
      return HandInOutcome.confirmed;
    } on FirebaseException catch (error) {
      if (lockQuizId != null && error.code == 'permission-denied') {
        // A ruleset that does not know the lock refuses the whole batch: the
        // answers are retried on their own before anything is concluded.
        try {
          await reference.set(data);
          await _writeGateReceipt(
            studentId: studentId,
            lectureId: gateLectureId,
            quizId: gateQuizId,
            submissionId: reference.id,
            score: gateScore,
            totalScore: gateTotalScore,
          );
          await _countSubmission(studentId);
          return HandInOutcome.confirmed;
        } on FirebaseException catch (retry) {
          refused = retry.code == 'permission-denied';
        }
      } else {
        refused = error.code == 'permission-denied';
      }
    }
    // Whatever the error said, the document is the answer.
    try {
      final existing = await reference.get();
      return existing.exists ? HandInOutcome.confirmed : HandInOutcome.failed;
    } on FirebaseException {
      // The read did not come back either. Nobody knows, and that is what the
      // student is told.
      return refused ? HandInOutcome.failed : HandInOutcome.unconfirmed;
    }
  }

  /// Counts a hand-in on the student record after the answers are already
  /// saved. This is the fallback path only, so a refusal here must never turn a
  /// confirmed hand-in into a failure: a ruleset that predates the counter
  /// refuses it, and the hand-in stands.
  Future<void> _countSubmission(String studentId) async {
    try {
      await _firestore.collection('students').doc(studentId).update({
        'submissionCount': FieldValue.increment(1),
      });
    } on FirebaseException {
      // The count is a safety net for the delete guard, not part of the hand-in.
    }
  }

  Future<void> _writeGateReceipt({
    required String studentId,
    required String lectureId,
    required String quizId,
    required String submissionId,
    required int? score,
    required int totalScore,
  }) async {
    try {
      await _firestore
          .collection('students')
          .doc(studentId)
          .collection('quizGates')
          .doc(lectureId)
          .set({
            'studentId': studentId,
            'lectureId': lectureId,
            'quizId': quizId,
            'submissionId': submissionId,
            'score': ?score,
            'totalScore': totalScore,
            'passed': quizPassedGate(score: score, totalScore: totalScore),
            'updatedAt': FieldValue.serverTimestamp(),
          });
    } on FirebaseException {
      // Fallback path only: the hand-in itself already landed.
    }
  }

  @override
  Future<Set<String>> getPassedQuizGateLectureIds() async {
    final user = _auth.currentUser;
    if (user == null) return const {};
    try {
      final userData = await userProfileCache.profileFor(_firestore, user.uid);
      final studentId = userData['studentId'];
      if (userData['role'] != 'student' ||
          studentId is! String ||
          studentId.isEmpty) {
        return const {};
      }
      final snapshot = await _firestore
          .collection('students')
          .doc(studentId)
          .collection('quizGates')
          .get();
      return {
        for (final document in snapshot.docs)
          if (document.data()['passed'] == true) document.id,
      };
    } on FirebaseException {
      return const {};
    }
  }

  @override
  Future<List<QuizResult>> getStudentQuizResults() async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');

    try {
      final userData = await userProfileCache.profileFor(_firestore, user.uid);
      final studentId = userData['studentId'];
      if (userData['role'] != 'student' ||
          studentId is! String ||
          studentId.isEmpty) {
        return const [];
      }

      // Filtering on studentId alone keeps this to the automatic single-field
      // index, so the results screen needs no composite index deployed.
      final snapshot = await _firestore
          .collection('submissions')
          .where('studentId', isEqualTo: studentId)
          .get();

      // Every distinct quiz is fetched once, all of them at the same time:
      // the results screen used to wait for one round trip per quiz in
      // sequence, so its load time grew with the student's history.
      final quizIds = <String>{
        for (final document in snapshot.docs)
          if (document.data()['quizId'] is String &&
              (document.data()['quizId'] as String).isNotEmpty)
            document.data()['quizId'] as String,
      };
      final loadedQuizzes = await Future.wait([
        for (final quizId in quizIds)
          () async {
            try {
              return await getQuiz(quizId);
            } on AppFailure {
              return null;
            }
          }(),
      ]);
      final quizCache = <String, LectureQuiz?>{
        for (final (index, quizId) in quizIds.indexed)
          quizId: loadedQuizzes[index],
      };
      final results = <QuizResult>[];
      for (final document in snapshot.docs) {
        final data = document.data();
        final quizId = data['quizId'];
        if (quizId is! String || quizId.isEmpty) continue;
        final quiz = quizCache[quizId];
        final submittedAt = data['submittedAt'];
        results.add(
          QuizResult(
            id: document.id,
            quizId: quizId,
            lectureId: data['lectureId'] as String? ?? quiz?.lectureId ?? '',
            quizTitle:
                data['quizTitle'] as String? ??
                quiz?.title ??
                'اختبار لم يعد متاحًا',
            type: quiz?.type ?? QuizType.quiz,
            totalScore:
                (data['totalScore'] as num?)?.toInt() ?? quiz?.totalScore ?? 0,
            score: (data['score'] as num?)?.toInt(),
            submittedAt: submittedAt is Timestamp ? submittedAt.toDate() : null,
          ),
        );
      }
      results.sort((left, right) {
        final leftDate = left.submittedAt;
        final rightDate = right.submittedAt;
        if (leftDate == null && rightDate == null) return 0;
        if (leftDate == null) return 1;
        if (rightDate == null) return -1;
        return rightDate.compareTo(leftDate);
      });
      return results;
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل نتائج الاختبارات.');
    }
  }

  List<QuizQuestion> _parseQuestions(dynamic value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map(
          (question) =>
              QuizQuestion.fromJson(Map<String, dynamic>.from(question)),
        )
        .toList(growable: false);
  }

  @override
  Future<Map<String, LectureProgress>> getStudentProgress() async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');

    try {
      final userData = await userProfileCache.profileFor(_firestore, user.uid);
      final studentId = userData['studentId'];
      if (userData['role'] != 'student' ||
          studentId is! String ||
          studentId.isEmpty) {
        return const {};
      }
      final snapshot = await _firestore
          .collection('students')
          .doc(studentId)
          .collection('progress')
          .get();
      return {
        for (final document in snapshot.docs)
          document.id: LectureProgress(
            lectureId: document.id,
            watchedPercent:
                (document.data()['watchedPercent'] as num?)?.toDouble() ?? 0,
            lastPositionSeconds:
                (document.data()['lastPositionSeconds'] as num?)?.toInt() ?? 0,
            durationSeconds:
                (document.data()['durationSeconds'] as num?)?.toInt() ?? 0,
            completed: document.data()['completed'] == true,
            watchedIntervals: [
              for (final value
                  in (document.data()['watchedIntervals'] as List? ?? const []))
                if (value is num) value.toInt(),
            ],
          ),
      };
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل تقدم المشاهدة.');
    }
  }

  @override
  Future<void> saveStudentProgress({
    required String lectureId,
    required int lastPositionSeconds,
    required int durationSeconds,
    required double watchedPercent,
    required List<int> watchedIntervals,
  }) async {
    final user = _auth.currentUser;
    if (user == null || durationSeconds <= 0 || lastPositionSeconds < 0) {
      throw const AppFailure('بيانات تقدم الفيديو غير صالحة.');
    }

    try {
      final userData = await userProfileCache.profileFor(_firestore, user.uid);
      final studentId = userData['studentId'];
      if (userData['role'] != 'student' ||
          studentId is! String ||
          studentId.isEmpty) {
        throw const AppFailure('حفظ التقدم متاح لحساب الطالب فقط.');
      }

      final progressReference = _firestore
          .collection('students')
          .doc(studentId)
          .collection('progress')
          .doc(lectureId);
      await _firestore.runTransaction((transaction) async {
        final existing = await transaction.get(progressReference);
        final previous = existing.data();
        // The stored length is the length the document keeps (the rules
        // refuse a changed one), so a player reporting a second more or
        // less than the baseline never makes every later save fail.
        final storedDuration =
            (previous?['durationSeconds'] as num?)?.toInt() ?? durationSeconds;
        // Real watched credit only grows: union this visit's played
        // stretches with the stored ones, and never drop below the
        // percent already credited — including a legacy percent written
        // by an older build, which had no stretches behind it.
        final intervals = mergeWatchedIntervals([
          for (final value
              in (previous?['watchedIntervals'] as List? ?? const []))
            if (value is num) value.toInt(),
          ...watchedIntervals,
        ], durationSeconds: storedDuration);
        final previousPercent =
            (previous?['watchedPercent'] as num?)?.toDouble() ?? 0;
        final percent = [
          previousPercent,
          watchedPercent.clamp(0.0, 1.0),
          storedDuration <= 0
              ? 0.0
              : watchedSecondsOf(intervals) / storedDuration,
        ].reduce(max).clamp(0.0, 1.0);
        // The resume point is simply where the student stopped last,
        // even if that is behind where they once were.
        final savedPosition = lastPositionSeconds > storedDuration
            ? storedDuration
            : lastPositionSeconds;

        transaction.set(progressReference, {
          'studentId': studentId,
          'lectureId': lectureId,
          'watchedPercent': percent,
          'watchedIntervals': intervals,
          'lastPositionSeconds': savedPosition,
          'durationSeconds': storedDuration,
          'completed': percent >= 0.8,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      });
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر حفظ تقدم المشاهدة.');
    }
  }

  @override
  Future<void> askTeacher({
    required String lectureId,
    required String question,
  }) async {
    final user = _auth.currentUser;
    final message = question.trim();
    if (user == null || message.length < 3 || message.length > 1000) {
      throw const AppFailure('اكتب سؤالًا من 3 إلى 1000 حرف.');
    }

    try {
      final userData = await userProfileCache.profileFor(_firestore, user.uid);
      final studentId = userData['studentId'];
      if (userData['role'] != 'student' ||
          studentId is! String ||
          studentId.isEmpty) {
        throw const AppFailure('إرسال الأسئلة متاح لحساب الطالب فقط.');
      }

      final studentData =
          (await _firestore.collection('students').doc(studentId).get()).data();
      final lecture = await getLecture(lectureId);
      if (studentData?['teacherId'] != lecture.teacherId ||
          studentData?['grade'] != lecture.grade) {
        throw const AppFailure('لا يمكنك إرسال سؤال عن هذه المحاضرة.');
      }

      await _firestore.collection('questions').add({
        'lectureId': lectureId,
        'studentId': studentId,
        'teacherId': lecture.teacherId,
        'message': message,
        'status': 'open',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر إرسال السؤال للمدرس.');
    }
  }

  @override
  Future<void> deleteLecture(String lectureId) async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');
    try {
      final lectureReference = _firestore.collection('lectures').doc(lectureId);
      final lectureData = (await lectureReference.get()).data();
      if (lectureData == null) {
        throw const AppFailure('المحاضرة غير موجودة.');
      }
      if (lectureData['teacherId'] != user.uid) {
        throw const AppFailure('حذف المحاضرة متاح للمدرس صاحبها فقط.');
      }

      final quizzes = await _firestore
          .collection('quizzes')
          .where('lectureId', isEqualTo: lectureId)
          .where('teacherId', isEqualTo: user.uid)
          .get();
      final quizIds = [for (final quiz in quizzes.docs) quiz.id];
      final submissions = await _firestore
          .collection('submissions')
          .where('lectureId', isEqualTo: lectureId)
          .where('teacherId', isEqualTo: user.uid)
          .get();
      final submitterIds = {
        for (final submission in submissions.docs)
          if (submission.data()['studentId'] is String)
            submission.data()['studentId'] as String,
      };
      final attendance = await _firestore
          .collection('attendance')
          .where('lectureId', isEqualTo: lectureId)
          .where('teacherId', isEqualTo: user.uid)
          .get();
      final questions = await _firestore
          .collection('questions')
          .where('lectureId', isEqualTo: lectureId)
          .where('teacherId', isEqualTo: user.uid)
          .get();
      final files = await lectureReference.collection('files').get();
      final studentIds = await _studentIdsOfTeacher(user.uid);

      // Everything that hangs off the lecture goes in phases, because
      // the rules only let some records go with their parent: an answer
      // key or an archived version only in the batch that deletes its
      // quiz (or after it), attendance only once the lecture itself is
      // gone. Records whose rules read a parent document also go in
      // small batches: a batch shares a 20 document-access budget in
      // the rules, and a 450-delete batch of them fails whole. XP
      // awards are deliberately not collected here: points already
      // earned stay.
      //
      // First, the records that carry the teacher's id on themselves:
      // results, questions, exam starts and the exit/reset trail.
      // Progress and the quiz-gate receipt are keyed by the lecture id
      // under every student, and an exam start by the quiz id, so those
      // refs are known without reading them; deleting one that was never
      // written is a no-op the rules allow. Exits and resets have no
      // fixed id, so they are read for the students who handed work
      // in — the ones who can have a trail the teacher sees.
      final ownRefs = <DocumentReference<Map<String, dynamic>>>[
        for (final submission in submissions.docs) submission.reference,
        for (final question in questions.docs) question.reference,
        for (final studentId in studentIds)
          for (final quizId in quizIds)
            _firestore
                .collection('students')
                .doc(studentId)
                .collection('examStarts')
                .doc(quizId),
      ];
      ownRefs.addAll(
        await _examTrailRefs(studentIds: submitterIds, quizIds: quizIds),
      );
      await _commitDeletes(ownRefs);

      // Files, progress and gate receipts prove ownership through the
      // lecture, so they go while it still exists, in small batches.
      await _commitDeletes([
        for (final file in files.docs) file.reference,
      ], chunkSize: 16);
      await _commitDeletes([
        for (final studentId in studentIds) ...[
          _firestore
              .collection('students')
              .doc(studentId)
              .collection('progress')
              .doc(lectureId),
          _firestore
              .collection('students')
              .doc(studentId)
              .collection('quizGates')
              .doc(lectureId),
        ],
      ], chunkSize: 8);

      // Each quiz goes with its answer keys and archived versions: the
      // quiz delete rides in the first of those batches, and any keys
      // or versions past it are orphans the rules let a teacher clear.
      for (final quiz in quizzes.docs) {
        final answerKey = await quiz.reference.collection('answerKey').get();
        // Archived quiz versions go with the quiz; nothing may point at
        // a quiz that no longer exists.
        final versions = await quiz.reference.collection('versions').get();
        await _commitDeletes(
          [
            for (final key in answerKey.docs) key.reference,
            for (final version in versions.docs) version.reference,
          ],
          chunkSize: 4,
          firstBatch: (batch) => batch.delete(quiz.reference),
        );
      }

      // Re-link the chain behind the deleted lecture starting in the
      // batch that removes it: the next lecture's gate must answer to
      // the previous surviving lecture, not to a document that no
      // longer exists, and every later lecture moves one place up.
      // Re-link updates read their new predecessor in the rules, so
      // they too go in small batches.
      final relink = await _relinkAfterDelete(
        teacherId: user.uid,
        deleted: lectureData,
        deletedId: lectureId,
      );
      for (var start = 0; start < relink.length || start == 0; start += 16) {
        final batch = _firestore.batch();
        if (start == 0) batch.delete(lectureReference);
        for (final (reference, data) in relink.skip(start).take(16)) {
          batch.update(reference, data);
        }
        await batch.commit();
        if (relink.isEmpty) break;
      }

      // Attendance last: it only deletes once its lecture is gone.
      await _commitDeletes([
        for (final record in attendance.docs) record.reference,
      ], chunkSize: 16);
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر حذف المحاضرة.');
    }
  }

  @override
  Future<void> deleteQuiz(String quizId) async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');
    try {
      final quizReference = _firestore.collection('quizzes').doc(quizId);
      final quizData = (await quizReference.get()).data();
      if (quizData == null) throw const AppFailure('الاختبار غير موجود.');
      if (quizData['teacherId'] != user.uid) {
        throw const AppFailure('حذف الاختبار متاح للمدرس صاحبه فقط.');
      }
      final lectureId = quizData['lectureId'] as String? ?? '';

      final submissions = await _firestore
          .collection('submissions')
          .where('quizId', isEqualTo: quizId)
          .where('teacherId', isEqualTo: user.uid)
          .get();
      final submitterIds = {
        for (final submission in submissions.docs)
          if (submission.data()['studentId'] is String)
            submission.data()['studentId'] as String,
      };
      final answerKey = await quizReference.collection('answerKey').get();
      final versions = await quizReference.collection('versions').get();
      final studentIds = await _studentIdsOfTeacher(user.uid);

      // Results, exam starts and the exit/reset trail carry the
      // teacher's id on themselves and go first. The gate receipt that
      // opened the next lecture names the quiz it was earned in; it
      // only exists for a student who handed work in, and it only goes
      // if this quiz is the one named — a receipt earned in another
      // quiz of the same lecture still counts. Its rules read the
      // lecture, so gate receipts go in small batches under the rules'
      // 20 document-access budget.
      final ownRefs = <DocumentReference<Map<String, dynamic>>>[
        for (final submission in submissions.docs) submission.reference,
        for (final studentId in studentIds)
          _firestore
              .collection('students')
              .doc(studentId)
              .collection('examStarts')
              .doc(quizId),
      ];
      ownRefs.addAll(
        await _examTrailRefs(studentIds: submitterIds, quizIds: [quizId]),
      );
      await _commitDeletes(ownRefs);

      final gateRefs = <DocumentReference<Map<String, dynamic>>>[];
      for (final studentId in submitterIds) {
        final gate = _firestore
            .collection('students')
            .doc(studentId)
            .collection('quizGates')
            .doc(lectureId);
        final gateData = (await gate.get()).data();
        if (gateData?['quizId'] == quizId) gateRefs.add(gate);
      }
      await _commitDeletes(gateRefs, chunkSize: 8);

      // The lecture's flag says the next lecture is gated by a quiz
      // here. If this was the last one, the flag must clear with the
      // quiz, or students who had not passed yet would be gated by a
      // quiz that is gone.
      var clearFlag = false;
      var remainingTypes = <String>{};
      var lectureExistsForTypes = false;
      if (lectureId.isNotEmpty) {
        final siblings = await _firestore
            .collection('quizzes')
            .where('lectureId', isEqualTo: lectureId)
            .where('teacherId', isEqualTo: user.uid)
            .get();
        final lectureExists =
            (await _firestore.collection('lectures').doc(lectureId).get())
                .exists;
        lectureExistsForTypes = lectureExists;
        clearFlag =
            lectureExists && siblings.docs.every((doc) => doc.id == quizId);
        remainingTypes = {
          for (final doc in siblings.docs)
            if (doc.id != quizId && doc.data()['type'] is String)
              doc.data()['type'] as String,
        };
      }

      // Answer keys and archived versions only delete with their quiz,
      // so the quiz delete (and the flag clear) rides in the first of
      // those batches; any past it are orphans the rules let a teacher
      // clear.
      await _commitDeletes(
        [
          for (final key in answerKey.docs) key.reference,
          for (final version in versions.docs) version.reference,
        ],
        chunkSize: 4,
        firstBatch: (batch) {
          batch.delete(quizReference);
          if (clearFlag) {
            batch.update(_firestore.collection('lectures').doc(lectureId), {
              'hasQuiz': false,
              'assessmentTypes': <String>[],
              'updatedAt': FieldValue.serverTimestamp(),
            });
          } else if (lectureExistsForTypes) {
            // Keep the type badges honest after a delete: rewrite the
            // denormalized kinds from the quizzes that remain.
            batch.update(_firestore.collection('lectures').doc(lectureId), {
              'assessmentTypes': remainingTypes.toList(),
              'lastAssessmentAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }
        },
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر حذف الاختبار.');
    }
  }

  Future<List<String>> _studentIdsOfTeacher(String teacherId) async {
    final students = await _firestore
        .collection('students')
        .where('teacherId', isEqualTo: teacherId)
        .get();
    return [for (final student in students.docs) student.id];
  }

  /// Exam exits and reset records for [quizIds] under [studentIds]. These
  /// are the trail of an assessment; when the assessment is deleted the
  /// trail goes with it, or it would point at a quiz that no longer exists.
  Future<List<DocumentReference<Map<String, dynamic>>>> _examTrailRefs({
    required Set<String> studentIds,
    required List<String> quizIds,
  }) async {
    final refs = <DocumentReference<Map<String, dynamic>>>[];
    for (final studentId in studentIds) {
      final student = _firestore.collection('students').doc(studentId);
      for (final quizId in quizIds) {
        for (final collection in ['examExits', 'examResets']) {
          final trail = await student
              .collection(collection)
              .where('quizId', isEqualTo: quizId)
              .get();
          refs.addAll([for (final record in trail.docs) record.reference]);
        }
      }
    }
    return refs;
  }

  /// The updates that close the gap a deleted lecture leaves in its chain:
  /// the lecture after it points at the deleted one's predecessor, and it
  /// and every later lecture in the same grade move one sequence place up.
  /// A legacy lecture without a sequence has no chain to close.
  Future<List<(DocumentReference<Map<String, dynamic>>, Map<String, dynamic>)>>
  _relinkAfterDelete({
    required String teacherId,
    required Map<String, dynamic> deleted,
    required String deletedId,
  }) async {
    final sequence = (deleted['sequence'] as num?)?.toInt() ?? 0;
    final grade = (deleted['grade'] as num?)?.toInt();
    if (sequence < 1 || grade == null) return const [];
    final mine = await _firestore
        .collection('lectures')
        .where('teacherId', isEqualTo: teacherId)
        .get();
    final later =
        mine.docs.where((doc) {
          final data = doc.data();
          return doc.id != deletedId &&
              (data['grade'] as num?)?.toInt() == grade &&
              ((data['sequence'] as num?)?.toInt() ?? 0) > sequence;
        }).toList()..sort(
          (a, b) => ((a.data()['sequence'] as num?)?.toInt() ?? 0).compareTo(
            (b.data()['sequence'] as num?)?.toInt() ?? 0,
          ),
        );
    return [
      for (final (index, doc) in later.indexed)
        (
          doc.reference,
          {
            'sequence': ((doc.data()['sequence'] as num).toInt()) - 1,
            if (index == 0)
              'previousLectureId': deleted['previousLectureId'] as String?,
            'updatedAt': FieldValue.serverTimestamp(),
          },
        ),
    ];
  }

  /// Deletes [refs] in batches. The default chunk stays under
  /// Firestore's 500-write batch limit and suits records whose delete
  /// rule reads no other document. Records whose rule reads a parent
  /// pass a small [chunkSize]: a batch shares a 20 document-access
  /// budget in the rules, and a large batch of them fails whole with
  /// an evaluation error. [firstBatch] adds writes to the first batch
  /// — the parent delete its children may only go with — and still
  /// runs when [refs] is empty, so the parent always goes.
  Future<void> _commitDeletes(
    List<DocumentReference<Map<String, dynamic>>> refs, {
    int chunkSize = 450,
    void Function(WriteBatch batch)? firstBatch,
  }) async {
    if (refs.isEmpty) {
      if (firstBatch == null) return;
      final batch = _firestore.batch();
      firstBatch(batch);
      await batch.commit();
      return;
    }
    for (var start = 0; start < refs.length; start += chunkSize) {
      final batch = _firestore.batch();
      if (start == 0) firstBatch?.call(batch);
      for (final ref in refs.skip(start).take(chunkSize)) {
        batch.delete(ref);
      }
      await batch.commit();
    }
  }

  Lecture _lectureFromData(String id, Map<String, dynamic> data) {
    final createdAt = data['createdAt'];
    return Lecture.fromJson({
      ...data,
      'id': id,
      if (createdAt is Timestamp) 'createdAt': createdAt.toDate(),
    });
  }
}
