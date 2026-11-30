import 'package:flas_/core/theme/app_theme.dart';
import 'package:flas_/core/theme/icons.dart';
import 'package:flas_/main_shell.dart';
import 'package:material_ui/material_ui.dart';

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    AppIcons icons = .rounded;

    return MaterialApp(
      theme: AppTheme.build(brightness: .light, icons: icons),
      darkTheme: AppTheme.build(brightness: .dark, icons: icons),
      home: const MainShell(),
    );
  }
}
