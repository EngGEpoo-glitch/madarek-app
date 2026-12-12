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

/// The three steps of a deletion, as an interface so the order can be tested
/// without Firebase. The Firebase repository supplies them; the tests supply
/// their own and check what ran and what did not.
abstract class AccountDeletionSteps {
  /// Throws when the password is wrong, the device is offline, or Firebase is
  /// throttling. Nothing may have been deleted when this throws.
  Future<void> reauthenticate(String password);

  /// Deletes the student record and the sign-in profile.
  Future<void> deleteRecords();

  /// Deletes the sign-in itself. Runs last: the steps before it need it alive.
  Future<void> deleteSignIn();
}

/// The order is the safety property: prove the password, delete the records,
/// then the sign-in. A failure at any step leaves the account usable and the
/// data where it was, instead of an account with no data that cannot be
/// deleted again.
class AccountDeletion {
  const AccountDeletion(this._steps);

  final AccountDeletionSteps _steps;

  Future<void> run({required String password}) async {
    if (password.isEmpty) {
      throw const AppFailure('اكتب كلمة المرور لتأكيد الحذف.');
    }
    await _steps.reauthenticate(password);
    await _steps.deleteRecords();
    await _steps.deleteSignIn();
  }
}

class FirestoreAccountDeletionRepository implements AccountDeletionRepository {
  FirestoreAccountDeletionRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  Future<void> deleteOwnAccount({required String password}) =>
      AccountDeletion(_FirebaseDeletionSteps(_auth, _firestore))
          .run(password: password);
}

class _FirebaseDeletionSteps implements AccountDeletionSteps {
  _FirebaseDeletionSteps(this._auth, this._firestore);

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  User get _user {
    final user = _auth.currentUser;
    if (user == null) throw const AppFailure('سجّل الدخول للمتابعة.');
    return user;
  }

  @override
  Future<void> reauthenticate(String password) async {
    final user = _user;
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
  }

  @override
  Future<void> deleteRecords() async {
    final user = _user;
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
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر حذف بيانات الحساب.');
    }
  }

  @override
  Future<void> deleteSignIn() async {
    try {
      await _user.delete();
    } on FirebaseAuthException catch (error) {
      if (error.code == 'requires-recent-login') {
        // Only reachable if the session aged out between the password check and
        // here, which is seconds. Say it plainly rather than pretending.
        throw const AppFailure(
          'انتهت صلاحية الجلسة قبل إتمام الحذف. سجّل الدخول من جديد وحاول مرة أخرى.',
        );
      }
      throw AppFailure(error.message ?? 'تعذر حذف حساب الدخول.');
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
