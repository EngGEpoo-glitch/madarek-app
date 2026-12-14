/// The passwords to try when a student signs in with a code.
///
/// The account's sign-in password is the code it was created with. A renewal
/// code names the same student but is not that password, so both are tried:
/// a renewed student gets in with the new code or the old one. The original
/// code comes from the code document itself, which is the only thing the app
/// may read before signing in; the student document stays closed.
library;

List<String> loginPasswordCandidates({
  required String enteredCode,
  required String? originalCode,
}) {
  final entered = enteredCode.trim();
  final original = (originalCode ?? '').trim();
  if (entered.isEmpty) {
    return original.isEmpty ? const <String>[] : <String>[original];
  }
  if (original.isEmpty || original == entered) return <String>[entered];
  return <String>[entered, original];
}
