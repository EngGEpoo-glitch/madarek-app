/// Public pages that belong to the app but live outside it.
///
/// Both pages are published as hosted pages and are readable by anyone with
/// the link: Google Play asks for a web page where a user can ask for their
/// account to be deleted, and the policy has to be readable without the app.
/// The URLs live here and nowhere else.
class AppLinks {
  AppLinks._();

  static const deleteAccountWebUrl = 'https://files.instinct.com/enm1b93im28f';

  static const privacyPolicyWebUrl = 'https://files.instinct.com/m4ja6qxnl2xv';
}
