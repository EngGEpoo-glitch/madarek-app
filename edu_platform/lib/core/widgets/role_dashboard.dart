import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/auth_provider.dart';
import '../../features/update/presentation/update_flow.dart';
import '../../features/update/presentation/widgets/update_widgets.dart';
import '../../shared/models/app_user.dart';

class RoleDashboard extends ConsumerWidget {
  const RoleDashboard({super.key, required this.role, required this.child});

  final UserRole role;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The wordmark belongs on the splash screen, not in the header.
            // The header names the screen and, under it, the role and the user.
            if (user != null)
              Text(
                '${role.label} • ${user.name}',
                style: Theme.of(context).textTheme.labelSmall,
              ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'الحساب',
            icon: const Icon(Icons.account_circle_outlined),
            onSelected: (value) {
              if (value == 'delete') context.push('/account/delete');
              if (value == 'update') checkForUpdates(context, ref);
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'update',
                child: Text('التحقق من التحديثات'),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: Text('حذف حسابي'),
              ),
              const PopupMenuItem(
                enabled: false,
                child: VersionLabel(),
              ),
            ],
          ),
          IconButton(
            tooltip: 'تسجيل الخروج',
            onPressed: () async {
              await ref.read(authControllerProvider.notifier).logout();
              if (context.mounted) context.go('/login');
            },
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          const UpdateBanner(),
          Expanded(child: child),
        ],
      ),
    );
  }
}
