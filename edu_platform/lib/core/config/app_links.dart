/// Public pages that belong to the app but live outside it.
///
/// Google Play asks for a web page where a user can ask for their account to
/// be deleted. The page itself is `web/delete-account/index.html` in this
/// repository; where it is hosted is the owner's decision, so the URL is one
/// constant here and nowhere else.
class AppLinks {
  AppLinks._();

  // TODO(owner): the page exists in this repo at web/delete-account/, but it
  // only answers on a real URL once the owner hosts it (GitHub Pages on this
  // repository is the obvious choice). Until then this URL is a placeholder.
  static const deleteAccountWebUrl =
      'https://enggepoo-glitch.github.io/madarek-app/delete-account/';
}
