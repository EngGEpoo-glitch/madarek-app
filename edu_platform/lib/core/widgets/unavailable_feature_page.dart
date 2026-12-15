import 'package:material_ui/material_ui.dart';

/// A feature that is kept in the app but is not working yet.
///
/// The screen stays reachable so nobody is left guessing whether it is missing
/// or broken, and it says plainly that it is not available instead of showing a
/// box that cannot answer.
class UnavailableFeaturePage extends StatelessWidget {
  const UnavailableFeaturePage({
    super.key,
    required this.title,
    this.note = 'الميزة دي مش متاحة في النسخة الحالية.',
  });

  final String title;
  final String note;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_clock_rounded, size: 48),
              const SizedBox(height: 12),
              const Text(
                'غير متاح',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(note, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    ),
  );
}
