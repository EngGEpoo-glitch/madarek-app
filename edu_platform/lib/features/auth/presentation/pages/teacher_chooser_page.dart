import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/providers/auth_provider.dart';
import '../../../../core/theme/borhan_theme.dart';
import '../../data/student_email_auth_service.dart';

/// The chooser a student with more than one teacher sees after sign-in.
/// Pure widget: choices and the selection callback are injected, so it is
/// widget-tested without Firebase and without new goldens.
class TeacherChooserPage extends StatelessWidget {
  const TeacherChooserPage({
    super.key,
    required this.choices,
    required this.onSelected,
    this.onAddTeacher,
  });

  final List<TeacherChoice> choices;
  final ValueChanged<TeacherChoice> onSelected;

  /// Entry to the add-another-teacher screen; null hides the button.
  final VoidCallback? onAddTeacher;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('اختر مدرسك')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'عندك أكتر من مدرس، ادخل عند مين النهاردة؟',
              style: TextStyle(
                color: colors.ink,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            for (final choice in choices)
              Card(
                child: ListTile(
                  leading: Icon(Icons.school_outlined, color: colors.gold),
                  title: Text(choice.label),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => onSelected(choice),
                ),
              ),
            if (onAddTeacher != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                key: const Key('chooser-add-teacher'),
                onPressed: onAddTeacher,
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('إضافة مدرس تاني بكود'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Route wrapper: one teacher goes straight to the dashboard, more than
/// one sees the chooser, none sees why there is nowhere to go.
class TeacherChooserRoutePage extends ConsumerWidget {
  const TeacherChooserRoutePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(studentEmailAuthServiceProvider);
    return FutureBuilder<List<TeacherChoice>>(
      future: service.teacherChoices(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final choices = snapshot.data ?? const <TeacherChoice>[];
        switch (decideTeacherEntry(choices)) {
          case TeacherEntryDecision.none:
            return Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'حسابك مش مربوط بمدرس لسه. كلم مدرسك يديك كود تفعيل.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () => context.go('/student/add-teacher'),
                        child: const Text('عندي كود، اربطني بمدرسي'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          case TeacherEntryDecision.direct:
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) context.go('/student');
            });
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          case TeacherEntryDecision.choose:
            return TeacherChooserPage(
              choices: choices,
              onAddTeacher: () => context.go('/student/add-teacher'),
              onSelected: (choice) async {
                await service.switchTeacher(choice.teacherId);
                if (context.mounted) context.go('/student');
              },
            );
        }
      },
    );
  }
}
