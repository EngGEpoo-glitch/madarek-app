import 'package:material_ui/material_ui.dart';

/// The one way a list asks for its next page.
///
/// A button rather than endless scrolling on purpose: it says how much is on
/// screen and lets the reader decide, and it cannot fire a query while a page
/// is already on its way.
class LoadMoreButton extends StatelessWidget {
  const LoadMoreButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Center(
        child: OutlinedButton.icon(
          key: const Key('load-more'),
          onPressed: onPressed,
          icon: const Icon(Icons.expand_more_rounded),
          label: const Text('حمّل المزيد'),
        ),
      ),
    );
  }
}
