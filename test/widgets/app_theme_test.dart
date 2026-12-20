import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loom/app.dart';
import 'package:loom/providers/clock.dart';
import 'package:loom/providers/looms_notifier.dart';
import 'package:loom/providers/ticker.dart';
import 'package:loom/screens/home_screen.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../helpers/fakes.dart';

void main() {
  Future<void> pumpWithBrightness(WidgetTester tester, Brightness b) async {
    tester.platformDispatcher.platformBrightnessTestValue = b;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final clock = FakeClock(DateTime.utc(2026, 12, 20, 9));
    final ticks = StreamController<DateTime>.broadcast();
    addTearDown(ticks.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(clock.call),
          loomRepositoryProvider.overrideWithValue(InMemoryLoomRepository()),
          tickerProvider.overrideWith((ref) => ticks.stream),
        ],
        child: const LoomApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  ShadThemeData themeOf(WidgetTester tester) =>
      ShadTheme.of(tester.element(find.byType(HomeScreen)));

  testWidgets('follows a dark phone setting', (tester) async {
    await pumpWithBrightness(tester, Brightness.dark);
    expect(themeOf(tester).brightness, Brightness.dark);
    expect(themeOf(tester).colorScheme.background, const Color(0xff09090b));
  });

  testWidgets('follows a light phone setting', (tester) async {
    await pumpWithBrightness(tester, Brightness.light);
    expect(themeOf(tester).brightness, Brightness.light);
    expect(themeOf(tester).colorScheme.background, const Color(0xffffffff));
  });
}
