import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/error/failures.dart';
import '../../../../shared/models/lecture_quiz.dart';
import '../../../../shared/models/xp_award.dart';
import '../../domain/repositories/xp_repository.dart';
import '../../../../core/data/user_profile_cache.dart';

/// XP kept as one immutable award document per source under
/// `students/{studentId}/xpAwards/{awardId}`, and summed when it is read.
///
/// Nothing writes a running total, so there is no total to inflate: an award is
/// worth exactly the value for its source, firestore.rules checks that value,
/// and the award id comes from the lecture or the submission, so one source can
/// only ever be counted once.
class FirestoreXpRepository implements XpRepository {
  FirestoreXpRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  Future<XpSummary> getStudentXp() async {
    final studentId = await _currentStudentId();
    try {
      final snapshot = await _awards(studentId).get();
      return XpSummary.fromAwards(
        snapshot.docs.map((doc) => XpAward.fromMap(doc.id, doc.data())),
      );
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل نقاط الخبرة.');
    }
  }

  @override
  Future<XpAward?> awardForLecture(String lectureId) async {
    final studentId = await _currentStudentId();
    return _award(
      studentId: studentId,
      awardId: XpAward.lectureAwardId(lectureId),
      source: XpSource.lecture,
      sourceId: lectureId,
      points: XpValues.lectureCompleted,
    );
  }

  @override
  Future<XpAward?> awardForQuiz({
    required String quizId,
    required QuizType quizType,
    required String submissionId,
  }) async {
    // Practice is training and can be retaken, so it earns nothing and writes
    // no award at all.
    if (quizType == QuizType.quiz) return null;
    final studentId = await _currentStudentId();
    return _award(
      studentId: studentId,
      awardId: XpAward.quizAwardId(submissionId),
      source: XpSource.quiz,
      sourceId: submissionId,
      points: XpValues.forQuizType(quizType),
    );
  }

  Future<XpAward?> _award({
    required String studentId,
    required String awardId,
    required XpSource source,
    required String sourceId,
    required int points,
  }) async {
    final reference = _awards(studentId).doc(awardId);
    final award = XpAward(
      id: awardId,
      source: source,
      sourceId: sourceId,
      points: points,
    );
    try {
      // The id is derived from the source, so an award that already exists is
      // this same source awarded before. Read first to keep the repeat quiet.
      if ((await reference.get()).exists) return null;
      await reference.set({
        'studentId': studentId,
        'source': source.name,
        'sourceId': sourceId,
        'points': points,
        'awardedAt': FieldValue.serverTimestamp(),
      });
      return award;
    } on FirebaseException catch (error) {
      // A second device can create the same award between the read and the
      // write. The rules refuse to overwrite an award, so a refusal here means
      // the source was already counted rather than that XP was lost.
      if (error.code == 'permission-denied' && await _awardExists(reference)) {
        return null;
      }
      throw AppFailure(error.message ?? 'تعذر حفظ نقاط الخبرة.');
    }
  }

  Future<bool> _awardExists(DocumentReference<Map<String, dynamic>> doc) async {
    try {
      return (await doc.get()).exists;
    } on FirebaseException {
      return false;
    }
  }

  CollectionReference<Map<String, dynamic>> _awards(String studentId) =>
      _firestore.collection('students').doc(studentId).collection('xpAwards');

  Future<String> _currentStudentId() async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول لعرض نقاط الخبرة.');
    try {
      final data = await userProfileCache.profileFor(_firestore, user.uid);
      final studentId = data['studentId'];
      if (data['role'] != 'student' ||
          studentId is! String ||
          studentId.isEmpty) {
        throw const AppFailure('نقاط الخبرة متاحة لحساب الطالب فقط.');
      }
      return studentId;
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر تحميل نقاط الخبرة.');
    }
  }
}
