import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'state/rewind_controller.dart';
import 'ui/workspace_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = RewindController();
  runApp(RewindApp(controller: controller));

  WidgetsBinding.instance.addPostFrameCallback((_) async {
    try {
      MediaKit.ensureInitialized();
      await controller.initialize();
    } catch (e) {
      controller.showToast('Init error: $e', important: true);
    }
  });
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
        return MaterialApp(
          title: 'Rewind',
          debugShowCheckedModeBanner: false,
          themeMode: themeMode,
          theme: ThemeData.light(useMaterial3: true),
          darkTheme: ThemeData.dark(useMaterial3: true),
          home: WorkspaceScreen(controller: controller),
        );
      },
    );
  }
}
