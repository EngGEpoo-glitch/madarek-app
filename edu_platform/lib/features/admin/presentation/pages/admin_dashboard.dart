import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/borhan_theme.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../providers/admin_providers.dart';
import '../widgets/admin_stat_card.dart';
import 'code_generation_page.dart';
import 'packages_management_page.dart';
import 'teacher_management_page.dart';

class AdminDashboard extends ConsumerWidget {
  const AdminDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(adminStatsProvider);
    return DefaultTabController(
      length: 3,
      child: RoleDashboard(
        role: UserRole.admin,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'إدارة المنصة',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'تابع المدرسين والطلاب والاشتراكات من مكان واحد.',
                    style: TextStyle(
                      color: BorhanColors.of(context).muted,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 14),
                  stats.when(
                    data: (value) => Row(
                      children: [
                        AdminStatCard(
                          title: 'إجمالي المدرسين',
                          value: '${value.totalTeachers}',
                          icon: Icons.school_rounded,
                          tint: AppTheme.primary,
                        ),
                        const SizedBox(width: 10),
                        AdminStatCard(
                          title: 'إجمالي الطلاب',
                          value: '${value.totalStudents}',
                          icon: Icons.groups_rounded,
                          tint: const Color(0xFF18A874),
                        ),
                      ],
                    ),
                    loading: () => const LinearProgressIndicator(),
                    error: (error, stackTrace) => Row(
                      children: [
                        Expanded(
                          child: Text(
                            error is AppFailure
                                ? error.message
                                : 'تعذر تحميل الإحصاءات.',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'إعادة تحميل الإحصاءات',
                          onPressed: () => ref.invalidate(adminStatsProvider),
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  AppButton.secondary(
                    label: 'المدرسين',
                    icon: Icons.groups_rounded,
                    onPressed: () => context.push('/admin/teachers'),
                  ),
                  const SizedBox(height: 10),
                  AppButton.secondary(
                    label: 'الأدمن المحدودون',
                    icon: Icons.admin_panel_settings_outlined,
                    onPressed: () => context.push('/admin/admins'),
                  ),
                  const SizedBox(height: 10),
                  AppButton.secondary(
                    label: 'بلاغات الدعم الفني',
                    icon: Icons.support_agent_rounded,
                    onPressed: () => context.push('/admin/support'),
                  ),
                ],
              ),
            ),
            const TabBar(
              tabs: [
                Tab(text: 'المدرسون'),
                Tab(text: 'الباقات'),
                Tab(text: 'توليد الأكواد'),
              ],
            ),
            const Expanded(
              child: TabBarView(
                children: [
                  TeacherManagementPage(),
                  PackagesManagementPage(),
                  CodeGenerationPage(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
