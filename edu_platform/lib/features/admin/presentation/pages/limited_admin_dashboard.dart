import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/borhan_theme.dart';
import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';
import 'code_generation_page.dart';
import 'packages_management_page.dart';
import 'renew_by_code_page.dart';
import 'teacher_management_page.dart';

/// The limited admin's whole world: teachers (add, archive, restore),
/// packages, full batches of codes, and renewal by code. There is no
/// student list, no student count, no support queue and no single-code
/// button here — and the Firestore rules refuse all of those anyway, so
/// this screen is a convenience, not the boundary.
class LimitedAdminDashboard extends ConsumerWidget {
  const LimitedAdminDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 4,
      child: RoleDashboard(
        role: UserRole.limitedAdmin,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'إدارة محدودة',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'المدرسون والباقات وباقات الأكواد والتجديد بالكود بس.',
                    style: TextStyle(
                      color: BorhanColors.of(context).muted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const TabBar(
              isScrollable: true,
              tabs: [
                Tab(text: 'المدرسون'),
                Tab(text: 'الباقات'),
                Tab(text: 'باقة أكواد'),
                Tab(text: 'تجديد بالكود'),
              ],
            ),
            const Expanded(
              child: TabBarView(
                children: [
                  TeacherManagementPage(limited: true),
                  PackagesManagementPage(limited: true),
                  CodeGenerationPage(limited: true),
                  RenewByCodePage(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
