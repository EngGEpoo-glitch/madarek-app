import 'package:material_ui/material_ui.dart';

/// Shows a short message at the bottom of the screen, replacing whatever
/// message is already showing.
///
/// Thirteen screens carried their own copy of this body before; each keeps its
/// own small method so its call sites and their mounted guards stay as they
/// were, and the body lives here once.
void showAppMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
