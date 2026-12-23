import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/auth_provider.dart';
import '../../features/update/presentation/update_flow.dart';
import '../../features/update/presentation/widgets/update_widgets.dart';
import '../../shared/models/app_user.dart';
import '../theme/app_theme.dart';
import '../theme/borhan_theme.dart';
import 'borhan_logo.dart';
import 'theme_toggle_button.dart';

class _Destination {
  const _Destination({
    required this.label,
    required this.icon,
    this.route,
    this.routes = const <String>[],
    this.opensMore = false,
    this.opensAccount = false,
  });

  final String label;
  final IconData icon;
  final String? route;
  final List<String> routes;
  final bool opensMore;
  final bool opensAccount;

  bool matches(String location) {
    if (route != null && location == route) return true;
    return routes.any(
      (prefix) => location == prefix || location.startsWith('$prefix/'),
    );
  }
}

class RoleDashboard extends ConsumerWidget {
  const RoleDashboard({super.key, required this.role, required this.child});

  final UserRole role;
  final Widget child;

  List<_Destination> get _destinations => switch (role) {
    UserRole.student => const [
      _Destination(
        label: 'الرئيسية',
        icon: Icons.home_rounded,
        route: '/student',
        routes: ['/lectures', '/quizzes'],
      ),
      _Destination(
        label: 'نتائجي',
        icon: Icons.emoji_events_outlined,
        route: '/student/results',
      ),
      _Destination(
        label: 'بلاغاتي',
        icon: Icons.support_agent_rounded,
        route: '/student/support',
      ),
      _Destination(
        label: 'حسابي',
        icon: Icons.person_outline_rounded,
        opensAccount: true,
      ),
    ],
    UserRole.teacher => const [
      _Destination(
        label: 'الرئيسية',
        icon: Icons.home_rounded,
        route: '/teacher',
        routes: ['/lectures'],
      ),
      _Destination(
        label: 'التصحيح',
        icon: Icons.fact_check_outlined,
        route: '/teacher/grading',
      ),
      _Destination(
        label: 'الأسئلة',
        icon: Icons.question_answer_outlined,
        route: '/teacher/questions',
      ),
      _Destination(
        label: 'الطلاب',
        icon: Icons.groups_outlined,
        route: '/teacher/students',
        routes: ['/teacher/students'],
      ),
      _Destination(
        label: 'المزيد',
        icon: Icons.grid_view_rounded,
        routes: ['/teacher/reports', '/teacher/honor-roll', '/teacher/support'],
        opensMore: true,
      ),
    ],
    UserRole.limitedAdmin => const [
      _Destination(
        label: 'الرئيسية',
        icon: Icons.home_rounded,
        route: '/limited-admin',
      ),
      _Destination(
        label: 'حسابي',
        icon: Icons.person_outline_rounded,
        opensAccount: true,
      ),
    ],
    UserRole.admin => const [
      _Destination(
        label: 'الرئيسية',
        icon: Icons.home_rounded,
        route: '/admin',
      ),
      _Destination(
        label: 'الدعم',
        icon: Icons.support_agent_rounded,
        route: '/admin/support',
      ),
      _Destination(
        label: 'حسابي',
        icon: Icons.person_outline_rounded,
        opensAccount: true,
      ),
    ],
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider);
    final colors = BorhanColors.of(context);
    final location = _matchedLocation(context);
    final destinations = _destinations;
    final selected = destinations.indexWhere(
      (destination) => destination.matches(location),
    );

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppTheme.primary,
                borderRadius: BorderRadius.circular(14),
              ),
              child: BorhanLogo(size: 26),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    user?.name ?? 'برهان',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BorhanType.cardTitle.copyWith(color: colors.ink),
                  ),
                  Text(
                    role.label,
                    style: BorhanType.caption.copyWith(color: colors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          const ThemeToggleButton(),
          IconButton(
            tooltip: 'الحساب',
            onPressed: () => _showAccountSheet(context, ref, user),
            icon: const Icon(Icons.account_circle_outlined),
          ),
          IconButton(
            tooltip: 'تسجيل الخروج',
            onPressed: () => _logout(context, ref),
            icon: const Icon(Icons.logout_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          const UpdateBanner(),
          Expanded(child: child),
        ],
      ),
      bottomNavigationBar: BorhanTabBar(
        items: [
          for (final destination in destinations)
            BorhanTabItem(label: destination.label, icon: destination.icon),
        ],
        index: selected < 0 ? 0 : selected,
        onChanged: (index) {
          final destination = destinations[index];
          if (destination.opensAccount) {
            _showAccountSheet(context, ref, user);
            return;
          }
          if (destination.opensMore) {
            _showMoreSheet(context, ref, user);
            return;
          }
          final route = destination.route;
          if (location.isNotEmpty && route != null && route != location) {
            context.go(route);
          }
        },
      ),
    );
  }

  String _matchedLocation(BuildContext context) {
    try {
      return GoRouterState.of(context).matchedLocation;
    } on GoError {
      // Widget tests and previews can mount a role page without a router.
      // The shell should still render; navigation stays disabled there.
      return '';
    }
  }

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    await ref.read(authControllerProvider.notifier).logout();
    if (context.mounted) context.go('/login');
  }

  void _showMoreSheet(BuildContext context, WidgetRef ref, AppUser? user) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'أدوات المدرس',
                style: BorhanType.section.copyWith(
                  color: BorhanColors.of(sheetContext).ink,
                ),
              ),
              const SizedBox(height: 12),
              _SheetAction(
                icon: Icons.add_circle_outline_rounded,
                title: 'إنشاء محاضرة جديدة',
                subtitle: 'محاضرة ومواد وامتحان في مكان واحد',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  context.push('/teacher/lectures/new');
                },
              ),
              _SheetAction(
                icon: Icons.chat_outlined,
                title: 'تقارير أولياء الأمور',
                subtitle: 'متابعة مستوى الطلاب وإرسال التقارير',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  context.go('/teacher/reports');
                },
              ),
              _SheetAction(
                icon: Icons.emoji_events_outlined,
                title: 'لوحة الشرف',
                subtitle: 'تكريم الطلاب المتفوقين',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  context.go('/teacher/honor-roll');
                },
              ),
              _SheetAction(
                icon: Icons.support_agent_rounded,
                title: 'بلاغات الدعم الفني',
                subtitle: 'مشكلات الطلاب وطلبات المساعدة',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  context.go('/teacher/support');
                },
              ),
              _SheetAction(
                icon: Icons.person_outline_rounded,
                title: 'حسابي',
                subtitle: 'التحديثات وإعدادات الحساب',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _showAccountSheet(context, ref, user);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAccountSheet(BuildContext context, WidgetRef ref, AppUser? user) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final colors = BorhanColors.of(sheetContext);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: AppTheme.primaryTint,
                      child: const Icon(
                        Icons.person_rounded,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user?.name ?? 'حساب برهان',
                            style: BorhanType.cardTitle.copyWith(
                              color: colors.ink,
                            ),
                          ),
                          Text(
                            role.label,
                            style: BorhanType.secondary.copyWith(
                              color: colors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const VersionLabel(),
                  ],
                ),
                const SizedBox(height: 16),
                if (role == UserRole.student)
                  _SheetAction(
                    icon: Icons.school_outlined,
                    title: 'إضافة مدرس تاني',
                    subtitle: 'اربط حسابك بمدرس جديد بكود التفعيل بتاعه',
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      context.push('/student/add-teacher');
                    },
                  ),
                _SheetAction(
                  icon: Icons.system_update_alt_rounded,
                  title: 'التحقق من التحديثات',
                  subtitle: 'التأكد من وجود إصدار أحدث',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    checkForUpdates(context, ref);
                  },
                ),
                // A limited admin's account is the owner's to suspend or
                // remove; it is never self-deleted from here.
                if (role != UserRole.limitedAdmin)
                  _SheetAction(
                    icon: Icons.delete_outline_rounded,
                    title: 'حذف حسابي',
                    subtitle: 'مراجعة خطوات حذف الحساب والبيانات',
                    danger: true,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      context.push('/account/delete');
                    },
                  ),
                _SheetAction(
                  icon: Icons.logout_rounded,
                  title: 'تسجيل الخروج',
                  subtitle: 'الخروج من هذا الجهاز',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _logout(context, ref);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SheetAction extends StatelessWidget {
  const _SheetAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    final color = danger ? colors.danger : colors.blue;
    return Card(
      margin: const EdgeInsets.only(bottom: BorhanSpace.cardGap),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: danger
              ? colors.danger.withValues(alpha: 0.1)
              : colors.blueSoft,
          child: Icon(icon, color: color, size: 21),
        ),
        title: Text(title, style: TextStyle(color: danger ? color : null)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_left_rounded),
      ),
    );
  }
}
