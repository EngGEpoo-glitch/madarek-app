/// The order an account deletion runs in, separated from Firebase so a test can
/// check it.
///
/// The order is the whole safety property here:
///   1. prove it is the owner (reauthentication),
///   2. delete the data,
///   3. delete the sign-in itself.
///
/// Reauthentication comes first so the common refusal ('requires-recent-login')
/// happens while every document still exists. The sign-in goes last because the
/// rules only let a signed-in owner delete their own documents; deleting it
/// first would leave the data behind with nobody able to remove it.
///
/// If step 3 fails after step 2, the data is gone and the sign-in is not. That
/// is reported as an unfinished deletion, and running it again finishes it:
/// there is nothing left to delete in step 2, and step 3 runs on its own.
Future<void> runAccountDeletion({
  required Future<void> Function() reauthenticate,
  required Future<void> Function() deleteData,
  required Future<void> Function() deleteLogin,
}) async {
  await reauthenticate();
  await deleteData();
  await deleteLogin();
}
