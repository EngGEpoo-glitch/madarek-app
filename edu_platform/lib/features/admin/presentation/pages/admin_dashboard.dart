import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import '../providers/admin_providers.dart';
import '../widgets/admin_stat_card.dart';
import 'code_generation_page.dart';
import 'packages_management_page.dart';
import 'teacher_management_page.dart';

class AdminDashboard extends ConsumerStatefulWidget {
  const AdminDashboard({super.key});

  @override
  ConsumerState<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends ConsumerState<AdminDashboard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureDemoLectureSeeded();
    });
  }

  @override
  Widget build(BuildContext context) {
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
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  stats.when(
                    data: (value) => Row(
                      children: [
                        AdminStatCard(
                          title: 'إجمالي المدرسين',
                          value: '${value.totalTeachers}',
                          icon: Icons.school_rounded,
                          tint: const Color(0xFF5B4FE9),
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

  Future<void> _ensureDemoLectureSeeded() async {
    try {
      final count = await ref
          .read(adminRepositoryProvider)
          .ensureDemoLectureSeeded(teacherName: 'محمد ايمن');
      if (mounted && count > 0) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('تم تجهيز محاضرة تجريبية للطالب.')),
          );
      }
    } on AppFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(failure.message)));
      }
    }
  }
}
