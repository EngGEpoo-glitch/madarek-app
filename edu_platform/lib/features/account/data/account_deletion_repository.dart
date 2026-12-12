import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/error/failures.dart';

/// Deletes the signed-in account and everything that belongs to it.
///
/// Play requires this to exist inside the app. The account holder's own
/// records go: the student record and the sign-in profile, then the sign-in
/// itself. What the student produced stays where the classroom keeps it
/// (submissions, points, progress, exam exits) and becomes unreachable the
/// moment the student record is gone, because every read rule for those
/// collections resolves through it. A true byte-level purge of those orphans
/// needs a server-side sweep, which is a backend decision for the owner.
///
/// For a teacher the sign-in profile and the sign-in go, and the lectures
/// and students stay: they belong to the classroom, and an administrator
/// cleans up what remains.
abstract class AccountDeletionRepository {
  /// Deletes the signed-in account and its data.
  ///
  /// [password] is the account's own password, asked for right here: Firebase
  /// refuses to delete a sign-in from a session that is not recent, and that
  /// refusal used to arrive after the records were already gone, leaving an
  /// account that could neither be used nor deleted. Proving the password first
  /// means the refusal happens before anything is touched.
  Future<void> deleteOwnAccount({required String password});
}

class FirestoreAccountDeletionRepository
    implements AccountDeletionRepository {
  FirestoreAccountDeletionRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  Future<void> deleteOwnAccount({required String password}) async {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');
    if (password.isEmpty) {
      throw const AppFailure('اكتب كلمة المرور لتأكيد الحذف.');
    }

    // Prove the session before deleting anything: this is the step that fails
    // for a stale session, and it must fail while the data is still there.
    final email = user.email;
    if (email == null || email.isEmpty) {
      throw const AppFailure('تعذر التحقق من حساب الدخول.');
    }
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email, password: password),
      );
    } on FirebaseAuthException catch (error) {
      throw AppFailure(switch (error.code) {
        'wrong-password' || 'invalid-credential' =>
          'كلمة المرور غير صحيحة. لم يُحذف أي شيء.',
        'too-many-requests' =>
          'محاولات كثيرة. انتظر قليلًا ثم حاول مرة أخرى.',
        'network-request-failed' =>
          'تعذر الاتصال. تحقق من الإنترنت وحاول مرة أخرى.',
        _ => 'تعذر تأكيد الحساب (${error.code}). لم يُحذف أي شيء.',
      });
    }

    try {
      final profileSnapshot = await _firestore
          .collection('users')
          .doc(user.uid)
          .get();
      final profile = profileSnapshot.data();
      final role = profile?['role'] as String?;

      if (role == 'student') {
        final studentId = profile?['studentId'] as String?;
        if (studentId is String && studentId.isNotEmpty) {
          await _firestore.collection('students').doc(studentId).delete();
        }
      }

      if (profileSnapshot.exists) {
        await _firestore.collection('users').doc(user.uid).delete();
      }

      // The sign-in itself goes last: every step before it needs the account
      // to still be there, and Firebase may refuse this one with
      // 'requires-recent-login' if the session is old.
      await user.delete();
    } on FirebaseAuthException catch (error) {
      if (error.code == 'requires-recent-login') {
        // Only reachable if the session aged out between the check above and
        // here, which is seconds. Say it plainly rather than pretending.
        throw const AppFailure(
          'انتهت صلاحية الجلسة قبل إتمام الحذف. سجّل الدخول من جديد وحاول مرة أخرى.',
        );
      }
      throw AppFailure(error.message ?? 'تعذر حذف حساب الدخول.');
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر حذف بيانات الحساب.');
    }
  }
}

/// Used by tests and by the mock flows.
class InMemoryAccountDeletionRepository implements AccountDeletionRepository {
  int calls = 0;
  String? lastPassword;
  Object? failWith;

  @override
  Future<void> deleteOwnAccount({required String password}) async {
    calls++;
    lastPassword = password;
    final failure = failWith;
    if (failure != null) {
      if (failure is Exception) throw failure;
      throw StateError(failure.toString());
    }
  }
}
