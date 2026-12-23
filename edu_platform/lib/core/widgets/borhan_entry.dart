import 'package:material_ui/material_ui.dart';

import '../theme/borhan_theme.dart';

/// حركة دخول خفيفة: ظهور وطلوع بسيط في 0.28 ثانية.
///
/// لو الجهاز مضبوط على تقليل الحركة، المحتوى بيظهر على طول من غير أي
/// حركة. بتتلف حوالين أي محتوى شاشة أو كارت.
class BorhanEntry extends StatefulWidget {
  const BorhanEntry({super.key, required this.child});

  final Widget child;

  @override
  State<BorhanEntry> createState() => _BorhanEntryState();
}

class _BorhanEntryState extends State<BorhanEntry>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: BorhanMotion.entry,
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: BorhanMotion.entryCurve,
  );
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, 0.03),
    end: Offset.zero,
  ).animate(_fade);

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}
