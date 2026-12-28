import 'package:flas_/core/theme/app_theme.dart';
import 'package:flas_/core/theme/motion.dart';
import 'package:flas_/core/theme/typography.dart';
import 'package:flas_/features/appearance/providers.dart';
import 'package:flas_/features/auth/data/auth_notifier.dart';
import 'package:flas_/features/sync/presentation/sync_error_listener.dart';
import 'package:flas_/features/sync/providers.dart';
import 'package:flas_/main_shell.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class MainApp extends ConsumerStatefulWidget {
  const MainApp({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _MainAppState();
}

class _MainAppState extends ConsumerState<MainApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.read(syncServiceProvider).trigger();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == .resumed) ref.read(syncServiceProvider).trigger();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authNotifierProvider, (_, session) {
      if (session != null) ref.read(syncServiceProvider).trigger();
    });

    final appearance = ref.watch(appearanceProvider);
    final fontFamily = AppFonts.byId(appearance.fontId).family;
    final icons = appearance.iconSet.icons;
    final motion = AppMotion(scale: appearance.motion.scale);

    return MaterialApp(
      theme: AppTheme.build(
        brightness: .light,
        fontFamily: fontFamily,
        icons: icons,
        motion: motion,
      ),
      darkTheme: AppTheme.build(
        brightness: .dark,
        fontFamily: fontFamily,
        icons: icons,
        motion: motion,
      ),
      themeMode: appearance.themeMode,
      themeAnimationDuration: motion.normal,
      home: const SyncErrorListener(child: MainShell()),
    );
  }
}
