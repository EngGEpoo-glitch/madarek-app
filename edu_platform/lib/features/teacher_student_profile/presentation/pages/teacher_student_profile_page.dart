import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/role_dashboard.dart';
import '../../../../shared/models/app_user.dart';

class TeacherStudentProfilePage extends ConsumerWidget {
  const TeacherStudentProfilePage({super.key, required this.studentId});

  final String studentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RoleDashboard(
      role: UserRole.teacher,
      child: Center(child: Text(studentId)),
    );
  }
}
