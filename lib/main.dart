import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'state/rewind_controller.dart';
import 'theme/rewind_theme.dart';
import 'ui/workspace_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final controller = RewindController();
  await controller.initialize();
  runApp(RewindApp(controller: controller));
}

class RewindApp extends StatelessWidget {
  final RewindController controller;
  const RewindApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final mode = controller.settings.appearanceMode;
        final themeMode = mode == 'Light'
            ? ThemeMode.light
            : (mode == 'Dark' ? ThemeMode.dark : ThemeMode.system);
        final accent = controller.accentColor;

        return MaterialApp(
          title: 'Rewind',
          debugShowCheckedModeBanner: false,
          themeMode: themeMode,
          theme: buildRewindThemeData(isLight: true, accent: accent),
          darkTheme: buildRewindThemeData(isLight: false, accent: accent),
          home: WorkspaceScreen(controller: controller),
        );
      },
    );
  }
}
