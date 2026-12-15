import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'account_deletion_steps.dart';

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
  /// Deletes the account, in the order [runAccountDeletion] describes. The
  /// password is what proves the person tapping delete is the owner.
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
      throw const AppFailure('اكتب كلمة المرور للتأكد إن الحساب حسابك.');
    }

    try {
      await runAccountDeletion(
        reauthenticate: () => _reauthenticate(user, password),
        deleteData: () => _deleteData(user),
        deleteLogin: user.delete,
      );
    } on FirebaseAuthException catch (error) {
      if (error.code == 'requires-recent-login') {
        throw const AppFailure(
          'كلمة المرور مش مقبولة دلوقتي. سجّل الخروج والدخول تاني وحاول الحذف.',
        );
      }
      if (error.code == 'wrong-password' || error.code == 'invalid-credential') {
        throw const AppFailure('كلمة المرور غلط. مفيش أي حاجة اتذحذفت.');
      }
      throw AppFailure(error.message ?? 'تعذر حذف حساب الدخول.');
    } on FirebaseException catch (error) {
      throw AppFailure(error.message ?? 'تعذر حذف بيانات الحساب.');
    }
  }

  /// Proves the caller is the owner before anything is removed.
  Future<void> _reauthenticate(User user, String password) async {
    final email = user.email;
    if (email == null || email.isEmpty) {
      throw const AppFailure('الحساب ده ملوش بريد إلكتروني، فمش ممكن التأكيد.');
    }
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: email, password: password),
    );
  }

  /// Removes the documents that belong to the account. Runs after the owner is
  /// proven and while the sign-in still exists, because the rules only let a
  /// signed-in owner delete their own documents.
  Future<void> _deleteData(User user) async {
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
  }
}

/// Used by tests and by the mock flows.
class InMemoryAccountDeletionRepository implements AccountDeletionRepository {
  int calls = 0;
  final List<String> passwords = [];
  Object? failWith;

  @override
  Future<void> deleteOwnAccount({required String password}) async {
    calls++;
    passwords.add(password);
    final failure = failWith;
    if (failure != null) {
      if (failure is Exception) throw failure;
      throw StateError(failure.toString());
    }
  }
}
