import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/exam_exit_repository.dart';
import '../../data/secure_screen.dart';

/// Keeps an exam in the app: screenshots are blocked, the page cannot be left
/// by accident, and leaving the app is called out when the student returns.
///
/// Each exit is recorded against the student's record, and the teacher sees the
/// count on the submission, so the warning says plainly that leaving shows up
/// there rather than threatening something that never happens.
class ExamGuard extends ConsumerStatefulWidget {
  const ExamGuard({super.key, required this.quizId, required this.child});

  final String quizId;
  final Widget child;

  @override
  ConsumerState<ExamGuard> createState() => _ExamGuardState();
}

class _ExamGuardState extends ConsumerState<ExamGuard>
    with WidgetsBindingObserver {
  bool _leftApp = false;
  bool _warningOpen = false;
  int _exits = 0;
  // Read once: dispose runs after the widget is detached, where ref is unsafe.
  late final SecureScreen _screen = ref.read(secureScreenProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _screen.setEnabled(true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _screen.setEnabled(false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _leftApp = true;
      return;
    }
    if (state == AppLifecycleState.resumed && _leftApp) {
      _leftApp = false;
      _exits++;
      _recordExit();
      _warnAboutLeaving();
    }
  }

  /// Written for the teacher to see. It never blocks the exam: a failed write
  /// only means this exit went unrecorded, and the student is warned either way.
  Future<void> _recordExit() async {
    try {
      await ref
          .read(examExitRepositoryProvider)
          .recordExit(quizId: widget.quizId, exitNumber: _exits);
    } catch (_) {
      // Deliberately ignored: a network failure must not interrupt the exam.
    }
  }

  Future<void> _warnAboutLeaving() async {
    if (_warningOpen || !mounted) return;
    _warningOpen = true;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded),
        // The default icon padding leaves a block of empty space above the
        // text, so the dialog reads as if something failed to load.
        iconPadding: const EdgeInsets.only(top: 18, bottom: 2),
        title: const Text('خرجت من الاختبار'),
        content: Text(
          [
            'لقد غادرت التطبيق أثناء الاختبار. ابقَ داخل التطبيق حتى تسلّم '
                'إجاباتك، فالوقت المتبقي يستمر في العد.',
            'يظهر هذا الخروج للمدرس في نتيجة الاختبار.',
            if (_exits > 1) 'عدد مرات الخروج: $_exits',
          ].join('\n\n'),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('متابعة الاختبار'),
          ),
        ],
      ),
    );
    _warningOpen = false;
  }

  Future<void> _confirmExit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إنهاء الاختبار؟'),
        content: const Text('إذا خرجت الآن لن تُسلَّم إجاباتك.'),
        // Getting back into the exam is the emphasised choice: a stray tap on
        // this dialog must not throw the answers away.
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('متابعة الاختبار'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('خروج'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmExit();
      },
      child: widget.child,
    );
  }
}

/// A short line that tells the student the rules of the mode are on.
class ExamModeBanner extends StatelessWidget {
  const ExamModeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: colors.secondaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Icon(
            Icons.shield_outlined,
            size: 16,
            color: colors.onSecondaryContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'وضع الاختبار مُفعَّل: لقطات الشاشة محجوبة، '
              'والخروج من التطبيق يُسجَّل ويظهر للمدرس',
              style: TextStyle(
                fontSize: 12,
                color: colors.onSecondaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
