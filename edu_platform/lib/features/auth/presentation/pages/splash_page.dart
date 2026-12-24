import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/providers/auth_provider.dart';
import '../../../../core/providers/lecture_content_provider.dart';
import '../../../../core/providers/lecture_provider.dart';
import '../../../lecture/domain/watch_progress.dart';
import '../../../../core/theme/borhan_theme.dart';
import '../../../../core/widgets/borhan_logo.dart';
import '../../../../shared/models/app_user.dart';
import '../../../student/presentation/providers/student_providers.dart';
import '../../../student/presentation/providers/xp_providers.dart';

/// شاشة الترحيب: اللوجو ينزل ويتفتح والصح الصفرا الرفيعة تترسم، بعدين
/// اللوجو يطلع لفوق وتظهر ٣ كروت، وبعدين يدخل على الشاشة اللي بعدها.
///
/// الكروت من بيانات الطالب الحقيقية لو مسجل دخول: اسمه، الدرس اللي وقف
/// عنده وتحته اسم المادة، وخبرته XP وصلت لفين. اللي مش مسجل يشوف نسخة
/// ترحيبية عامة من غير أي بيانات وهمية.
class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({super.key});

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage> {
  bool _showCards = false;
  Timer? _cardsTimer;
  Timer? _leaveTimer;

  @override
  void initState() {
    super.initState();
    _cardsTimer = Timer(const Duration(milliseconds: 2900), () {
      if (mounted) setState(() => _showCards = true);
    });
    _leaveTimer = Timer(const Duration(milliseconds: 5400), _leave);
  }

  void _leave() {
    if (!mounted) return;
    final user = ref.read(authControllerProvider);
    context.go(user?.role.route ?? '/login');
  }

  @override
  void dispose() {
    _cardsTimer?.cancel();
    _leaveTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    final isDark = colors.brightness == Brightness.dark;
    final user = ref.watch(authControllerProvider);
    return Scaffold(
      // The full animation and timing stay exactly as they are; a tap
      // after the welcome cards appear is the student's own choice to
      // enter now instead of waiting out the rest of the welcome.
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _showCards ? _leave : null,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [colors.page, colors.pageBottom],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 650),
                    curve: Curves.easeOutCubic,
                    height: _showCards ? 36 : 190,
                  ),
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 300,
                        height: 300,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              colors.gold.withValues(
                                alpha: isDark ? 0.30 : 0.20,
                              ),
                              colors.gold.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                      AnimatedScale(
                        duration: const Duration(milliseconds: 650),
                        curve: Curves.easeOutCubic,
                        scale: _showCards ? 0.72 : 1,
                        child: const BorhanAnimatedLogo(size: 190),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 500),
                      opacity: _showCards ? 1 : 0,
                      child: AnimatedSlide(
                        duration: const Duration(milliseconds: 650),
                        curve: Curves.easeOutCubic,
                        offset: _showCards
                            ? Offset.zero
                            : const Offset(0, 0.12),
                        child: _WelcomeCards(user: user),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WelcomeCards extends ConsumerWidget {
  const _WelcomeCards({required this.user});

  final AppUser? user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUser = user;
    if (currentUser == null) {
      return const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Card(
            icon: Icons.waving_hand_rounded,
            title: 'أهلًا بيك في برهان',
            subtitle: 'دروسك وامتحاناتك ودرجاتك في مكان واحد',
          ),
          _Card(
            icon: Icons.menu_book_rounded,
            title: 'كمّل من حيث وقفت',
            subtitle: 'هنفتكر آخر درس وصلت له ونكمل معاك',
          ),
          _Card(
            icon: Icons.star_rounded,
            title: 'اجمع خبرة XP',
            subtitle: 'كل درس وامتحان بيقرّبك من المستوى اللي بعده',
          ),
        ],
      );
    }
    if (currentUser.role != UserRole.student) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Card(
            icon: Icons.waving_hand_rounded,
            title: 'أهلًا بيك، ${currentUser.name}',
            subtitle: 'كمّل من حيث وقفت',
          ),
          const _Card(
            icon: Icons.school_rounded,
            title: 'طلابك ودروسك جاهزين',
            subtitle: 'راجع التصحيح والأسئلة الجديدة',
          ),
          const _Card(
            icon: Icons.insights_rounded,
            title: 'متابعة لحظة بلحظة',
            subtitle: 'درجات وتقارير أولياء الأمور من مكان واحد',
          ),
        ],
      );
    }
    final student = ref.watch(currentStudentProvider).asData?.value;
    final lectures = ref.watch(lecturesProvider).asData?.value ?? const [];
    final progress =
        ref.watch(studentLectureProgressProvider).asData?.value ?? const {};
    final xp = ref.watch(studentXpProvider).asData?.value;
    final nextLecture = lectures
        .where((lecture) => !(progress[lecture.id]?.completed ?? false))
        .firstOrNull;
    final subject = student?.subject ?? '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Card(
          icon: Icons.waving_hand_rounded,
          title: 'أهلًا بيك، ${student?.name ?? currentUser.name}',
          subtitle: 'كمّل من حيث وقفت',
        ),
        _Card(
          icon: Icons.menu_book_rounded,
          title: nextLecture == null
              ? 'خلصت كل دروسك'
              : 'الدرس اللي وقفت عنده: ${nextLecture.title}',
          subtitle:
              nextLecture != null &&
                  (progress[nextLecture.id]?.lastPositionSeconds ?? 0) > 0
              ? 'وقفت عند ${positionClockLabel(progress[nextLecture.id]!.lastPositionSeconds)}'
                    ' • شاهدت فعليًا ${(progress[nextLecture.id]!.watchedPercent * 100).round()}٪'
              : (subject.isEmpty ? 'من دروس مدرسك' : subject),
        ),
        _Card(
          icon: Icons.star_rounded,
          title: xp == null
              ? 'خبرتك XP'
              : 'خبرتك ${xp.total} XP — المستوى ${xp.level}',
          subtitle: xp == null
              ? 'كل درس بيقرّبك من المستوى اللي بعده'
              : 'فاضلك ${100 - (xp.total % 100)} XP على المستوى ${xp.level + 1}',
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = BorhanColors.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: colors.blueSoft,
          child: Icon(icon, color: colors.blue),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(subtitle),
      ),
    );
  }
}
