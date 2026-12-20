import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loom/app.dart';
import 'package:loom/models/loom.dart';
import 'package:loom/providers/clock.dart';
import 'package:loom/providers/looms_notifier.dart';
import 'package:loom/providers/ticker.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../helpers/fakes.dart';

const emptyTitle = 'No looms yet';
const emptyText =
    'Create a loom for each task you want to time. They keep counting even when Loom is closed.';

void main() {
  final t0 = DateTime.utc(2026, 12, 20, 9);
  late FakeClock clock;
  late InMemoryLoomRepository repo;
  late StreamController<DateTime> ticks;

  setUp(() {
    clock = FakeClock(t0);
    repo = InMemoryLoomRepository();
    ticks = StreamController<DateTime>.broadcast();
  });

  tearDown(() => ticks.close());

  Loom stored({
    String id = 'a',
    String name = 'Deep work',
    Duration accumulated = Duration.zero,
  }) =>
      Loom(id: id, name: name, createdAt: t0, accumulated: accumulated);

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(clock.call),
          loomRepositoryProvider.overrideWithValue(repo),
          tickerProvider.overrideWith((ref) => ticks.stream),
        ],
        child: const LoomApp(),
      ),
    );
  }

  Future<void> pumpLoaded(WidgetTester tester) async {
    await pumpApp(tester);
    await tester.pumpAndSettle();
  }

  Future<void> tick(WidgetTester tester) async {
    ticks.add(clock.now);
    await tester.pumpAndSettle();
  }

  Finder headerNewButton() => find.widgetWithText(ShadButton, 'New loom').first;

  testWidgets('shows a spinner, then the empty state', (tester) async {
    await pumpApp(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text(emptyTitle), findsOneWidget);
    expect(find.text(emptyText), findsOneWidget);
  });

  testWidgets('header shows the running summary', (tester) async {
    repo = InMemoryLoomRepository(initial: [
      stored(id: 'a', name: 'A').start(t0),
      stored(id: 'b', name: 'B').start(t0),
      stored(id: 'c', name: 'C'),
    ]);
    await pumpLoaded(tester);

    expect(find.text('2 running · 3 looms'), findsOneWidget);
  });

  testWidgets('adding a loom shows it paused at 0:00:00', (tester) async {
    await pumpLoaded(tester);

    await tester.tap(headerNewButton());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), '  Deep work ');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Deep work'), findsOneWidget);
    expect(find.text('0:00:00'), findsOneWidget);
    expect(find.bySemanticsLabel('Start'), findsOneWidget);
    expect(repo.saved.single.name, 'Deep work');
  });

  testWidgets('play starts the loom and the time follows the ticker',
      (tester) async {
    repo = InMemoryLoomRepository(initial: [stored()]);
    await pumpLoaded(tester);
    expect(find.text('Running'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Start'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Pause'), findsOneWidget);
    expect(find.text('Running'), findsOneWidget);

    clock.advance(const Duration(seconds: 65));
    await tick(tester);
    expect(find.text('0:01:05'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Pause'));
    await tester.pumpAndSettle();
    clock.advance(const Duration(minutes: 10));
    await tick(tester);

    expect(find.text('0:01:05'), findsOneWidget);
    expect(find.bySemanticsLabel('Start'), findsOneWidget);
    expect(find.text('Running'), findsNothing);
  });

  testWidgets('long names ellipsize on a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    repo = InMemoryLoomRepository(initial: [
      stored(id: 'a', name: 'a' * 40).start(t0),
      stored(id: 'b', name: 'b' * 40, accumulated: const Duration(hours: 1000)),
    ]);

    await pumpLoaded(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('1000:00:00'), findsOneWidget);
  });

  testWidgets('shows a toast when a save fails', (tester) async {
    repo = InMemoryLoomRepository(initial: [stored()]);
    await pumpLoaded(tester);
    repo.failNextSaveWith = Exception('disk full');

    await tester.tap(find.bySemanticsLabel('Start'));
    await tester.pumpAndSettle();

    expect(find.text("Couldn't save"), findsOneWidget);
    expect(find.text('Changes may be lost if the app closes.'), findsOneWidget);
  });

  testWidgets('shows a toast when stored data was recovered', (tester) async {
    repo = InMemoryLoomRepository(recovered: true);
    await pumpLoaded(tester);

    expect(find.text("Saved data couldn't be read"), findsOneWidget);
    expect(find.text('A backup was kept and Loom started fresh.'), findsOneWidget);
    expect(find.text(emptyTitle), findsOneWidget);
  });

  testWidgets('load error offers Retry', (tester) async {
    repo.failNextLoadWith = Exception('storage unavailable');
    await pumpLoaded(tester);
    // Riverpod 3 also reports provider errors to the zone; collect it.
    tester.takeException();

    expect(find.text("Couldn't load your looms"), findsOneWidget);
    expect(find.text('Something went wrong reading your saved looms.'),
        findsOneWidget);
    await tester.tap(find.widgetWithText(ShadButton, 'Retry'));
    await tester.pumpAndSettle();

    expect(find.text(emptyTitle), findsOneWidget);
  });
}
