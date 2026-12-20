import 'package:flutter/material.dart';
import 'package:loom/screens/home_screen.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Root widget: shadcn_ui's Zinc theme in light and dark, following the
/// phone's setting.
///
/// A MaterialApp still sits underneath (via [ShadApp.custom]) so Scaffold
/// and SafeArea keep working; every visible widget is a shadcn one.
class LoomApp extends StatelessWidget {
  const LoomApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ShadApp.custom(
      themeMode: ThemeMode.system,
      theme: ShadThemeData(
        brightness: Brightness.light,
        colorScheme: const ShadZincColorScheme.light(),
      ),
      darkTheme: ShadThemeData(
        brightness: Brightness.dark,
        colorScheme: const ShadZincColorScheme.dark(),
      ),
      appBuilder: (context) => MaterialApp(
        title: 'Loom',
        theme: Theme.of(context),
        localizationsDelegates: const [GlobalShadLocalizations.delegate],
        builder: (context, child) => ShadAppBuilder(child: child!),
        home: const HomeScreen(),
      ),
    );
  }
}
