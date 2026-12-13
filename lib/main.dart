import 'dart:async';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'state/rewind_controller.dart';
import 'theme/rewind_theme.dart';
import 'ui/workspace_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    MediaKit.ensureInitialized();
  } catch (e) {
    debugPrint('MediaKit init warning: $e');
  }
  final controller = RewindController();
  runApp(RewindApp(controller: controller));
}

class RewindApp extends StatefulWidget {
  final RewindController controller;
  const RewindApp({super.key, required this.controller});

  @override
  State<RewindApp> createState() => _RewindAppState();
}

class _RewindAppState extends State<RewindApp> {
  @override
  void initState() {
    super.initState();
    unawaited(_bootController());
  }

  Future<void> _bootController() async {
    try {
      await widget.controller.initialize();
    } catch (e) {
      debugPrint('RewindController init warning: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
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



