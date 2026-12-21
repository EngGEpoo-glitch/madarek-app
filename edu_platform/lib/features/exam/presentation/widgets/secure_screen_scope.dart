import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/secure_screen.dart';

/// Turns the operating system's screen protection on for as long as [child]
/// is on screen, and off again when it leaves.
///
/// This is the plain form of the protection: screenshots and screen
/// recording are blocked (Android `FLAG_SECURE`), nothing else about the
/// page changes. The quiz screen keeps its stronger ExamGuard — exit
/// recording and the leave warning on top of the same flag — while the
/// lecture video screen only needs the flag itself.
///
/// Scopes may overlap (a quiz opened over a video, a fullscreen player):
/// [PlatformSecureScreen] counts its holders, so the flag only clears when
/// the last protected screen leaves. Everywhere else in the app the flag
/// is off and screenshots work as usual.
///
/// What this cannot do: stop a second phone pointed at the screen. No
/// window flag can; it only closes the capture paths on this device.
class SecureScreenScope extends ConsumerStatefulWidget {
  const SecureScreenScope({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<SecureScreenScope> createState() => _SecureScreenScopeState();
}

class _SecureScreenScopeState extends ConsumerState<SecureScreenScope> {
  // Read once: dispose runs after the widget is detached, where ref is unsafe.
  late final SecureScreen _screen = ref.read(secureScreenProvider);

  @override
  void initState() {
    super.initState();
    _screen.setEnabled(true);
  }

  @override
  void dispose() {
    _screen.setEnabled(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
