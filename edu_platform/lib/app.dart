import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

class MadarekApp extends ConsumerWidget {
  const MadarekApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'برهان',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      // Light stays the default. The dark theme is built and ready, and the
      // preview turns it on with --dart-define=BORHAN_DARK=true, so nothing
      // changes for a student whose phone is in dark mode until that is decided.
      themeMode: const bool.fromEnvironment('BORHAN_DARK')
          ? ThemeMode.dark
          : ThemeMode.light,
      routerConfig: router,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
