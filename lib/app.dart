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
      theme: _theme(Brightness.light, const ShadZincColorScheme.light()),
      darkTheme: _theme(Brightness.dark, const ShadZincColorScheme.dark()),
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

// shadcn's defaults for small screens are made for the web: edge-to-edge
// square dialogs, centred text and Cancel above the main action. Loom is a
// phone app, so keep rounded corners, left-aligned text and the main
// action on top, as in the mockups.
ShadThemeData _theme(Brightness brightness, ShadColorScheme colorScheme) {
  const dialog = ShadDialogTheme(
    removeBorderRadiusWhenTiny: false,
    radius: BorderRadius.all(Radius.circular(12)),
    titleTextAlign: TextAlign.start,
    descriptionTextAlign: TextAlign.start,
    actionsVerticalDirection: VerticalDirection.down,
  );
  return ShadThemeData(
    brightness: brightness,
    colorScheme: colorScheme,
    primaryDialogTheme: dialog,
    alertDialogTheme: dialog,
    sheetTheme: const ShadSheetTheme(
      removeBorderRadiusWhenTiny: false,
      radius: BorderRadius.vertical(top: Radius.circular(16)),
      titleTextAlign: TextAlign.start,
      descriptionTextAlign: TextAlign.start,
      crossAxisAlignment: CrossAxisAlignment.start,
    ),
  );
}
