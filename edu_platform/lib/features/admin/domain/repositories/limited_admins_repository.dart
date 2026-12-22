import '../../../../core/error/failures.dart';
import '../models/limited_admin.dart';

/// Limited-admin accounts and renewal by code.
///
/// Creating, listing, suspending and restoring limited admins is the
/// owner's alone — the Firestore rules refuse all of it to a limited admin,
/// so one can never mint or un-suspend another. Renewal by code is the
/// limited admin's own tool: they enter a code, never see a student, and
/// the rules move exactly one date by one month.
abstract interface class LimitedAdminsRepository {
  /// Every limited admin, name-sorted. Owner only.
  Future<List<LimitedAdminProfile>> getLimitedAdmins();

  /// Creates a limited admin who signs in from the student code field with
  /// [code] (8 characters, the same alphabet as student codes). The code
  /// is the account's password; it is shown to the owner once, at creation,
  /// and never stored where a list screen could read it back.
  Future<LimitedAdminProfile> createLimitedAdmin({
    required String name,
    required String code,
  });

  /// Suspends or restores a limited admin. Suspending deletes nothing:
  /// the account, its code and its past work stay, and restoring brings
  /// the same code back to life. Owner only.
  Future<void> setLimitedAdminSuspended({
    required String adminId,
    required bool suspended,
  });

  /// Renews by code alone, without reading any student record. A used
  /// student code extends that student's plan by one month; an unused
  /// code from a teacher's batch extends the code's own validity by one
  /// month. Throws an [AppFailure] with a plain message when the code
  /// cannot be renewed — the reason never names student data.
  Future<RenewalByCodeOutcome> renewByCode(String code);
}
