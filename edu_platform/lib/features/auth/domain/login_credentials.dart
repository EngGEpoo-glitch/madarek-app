/// The passwords to try when a student signs in with a code.
///
/// The account's sign-in password is the code it was created with. A renewal
/// code names the same student but is not that password, so both are tried:
/// a renewed student gets in with the new code or the old one. The student
/// never has to remember which of the two is the "real" one, and renewing does
/// not lock anybody out.
library;

List<String> loginPasswordCandidates({
  required String enteredCode,
  required String? activationCode,
}) {
  final entered = enteredCode.trim();
  final original = (activationCode ?? '').trim();
  if (entered.isEmpty) {
    return original.isEmpty ? const <String>[] : <String>[original];
  }
  if (original.isEmpty || original == entered) return <String>[entered];
  return <String>[entered, original];
}
