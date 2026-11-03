import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loom/app.dart';
import 'package:loom/models/loom.dart';
import 'package:loom/providers/clock.dart';
import 'package:loom/providers/looms_notifier.dart';
import 'package:loom/providers/ticker.dart';
import 'package:loom/screens/home_screen.dart';

import '../helpers/fakes.dart';

const emptyText = 'No looms yet. Tap + to start one.';

void main() {
  final t0 = DateTime.utc(2026, 11, 3, 9);
  late FakeClock clock;
  late InMemoryLoomRepository repo;
  late StreamController<DateTime> ticks;

  setUp(() {
    clock = FakeClock(t0);
    repo = InMemoryLoomRepository();
    ticks = StreamController<DateTime>.broadcast();
  });

  tearDown(() => ticks.close());

  Loom stored({Duration accumulated = Duration.zero}) => Loom(
        id: 'a',
        name: 'Deep work',
        createdAt: t0,
        accumulated: accumulated,
      );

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

  /// Emits one tick at the fake clock's current time.
  Future<void> tick(WidgetTester tester) async {
    ticks.add(clock.now);
    await tester.pumpAndSettle();
  }

  Future<void> chooseMenuItem(WidgetTester tester, String item) async {
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(item));
    await tester.pumpAndSettle();
  }

  testWidgets('shows a spinner, then the empty state', (tester) async {
    await pumpApp(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text(emptyText), findsOneWidget);
  });

  testWidgets('adding a loom shows it paused at 0:00:00', (tester) async {
    await pumpLoaded(tester);

    await tester.tap(find.byTooltip('New loom'));
    await tester.pumpAndSettle();
    expect(find.text('New loom'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  Deep work ');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(find.text('Deep work'), findsOneWidget);
    expect(find.text('0:00:00'), findsOneWidget);
    expect(find.byTooltip('Start'), findsOneWidget);
    expect(repo.saved.single.name, 'Deep work');
  });

  testWidgets('the name dialog blocks invalid names', (tester) async {
    await pumpLoaded(tester);

    await tester.tap(find.byTooltip('New loom'));
    await tester.pumpAndSettle();

    FilledButton save() =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'));
    expect(save().onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'a' * 41);
    await tester.pump();
    expect(save().onPressed, isNull);
    expect(find.text('Name must be 40 characters or fewer'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text(emptyText), findsOneWidget);
    expect(repo.saveCount, 0);
  });

  testWidgets('play starts the loom and the time follows the ticker',
      (tester) async {
    repo = InMemoryLoomRepository(initial: [stored()]);
    await pumpLoaded(tester);

    await tester.tap(find.byTooltip('Start'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Pause'), findsOneWidget);

    clock.advance(const Duration(seconds: 65));
    await tick(tester);
    expect(find.text('0:01:05'), findsOneWidget);

    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    clock.advance(const Duration(minutes: 10));
    await tick(tester);

    expect(find.text('0:01:05'), findsOneWidget);
    expect(find.byTooltip('Start'), findsOneWidget);
  });

  testWidgets('reset asks for confirmation', (tester) async {
    repo = InMemoryLoomRepository(
      initial: [stored(accumulated: const Duration(minutes: 5))],
    );
    await pumpLoaded(tester);
    expect(find.text('0:05:00'), findsOneWidget);

    await chooseMenuItem(tester, 'Reset');
    expect(find.text("Reset 'Deep work' to 0:00:00?"), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('0:05:00'), findsOneWidget);

    await chooseMenuItem(tester, 'Reset');
    await tester.tap(find.widgetWithText(FilledButton, 'Reset'));
    await tester.pumpAndSettle();

    expect(find.text('0:00:00'), findsOneWidget);
    expect(repo.saved.single.accumulated, Duration.zero);
  });

  testWidgets('rename updates the card', (tester) async {
    repo = InMemoryLoomRepository(initial: [stored()]);
    await pumpLoaded(tester);

    await chooseMenuItem(tester, 'Rename');
    expect(find.text('Rename loom'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Reading');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(find.text('Reading'), findsOneWidget);
    expect(find.text('Deep work'), findsNothing);
    expect(repo.saved.single.name, 'Reading');
  });

  testWidgets('deleting a running loom removes it', (tester) async {
    repo = InMemoryLoomRepository(initial: [stored().start(t0)]);
    await pumpLoaded(tester);
    final container =
        ProviderScope.containerOf(tester.element(find.byType(HomeScreen)));
    expect(find.byTooltip('Pause'), findsOneWidget);
    expect(container.exists(tickerProvider), isTrue);

    await chooseMenuItem(tester, 'Delete');
    expect(find.text("Delete 'Deep work'?"), findsOneWidget);
    expect(find.text('Its tracked time will be lost.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text(emptyText), findsOneWidget);
    expect(repo.saved, isEmpty);
    expect(container.exists(tickerProvider), isFalse,
        reason: 'nothing is running, so the ticker should be disposed');
  });

  testWidgets('shows a SnackBar when a save fails', (tester) async {
    repo = InMemoryLoomRepository(initial: [stored()]);
    await pumpLoaded(tester);
    repo.failNextSaveWith = Exception('disk full');

    await tester.tap(find.byTooltip('Start'));
    await tester.pumpAndSettle();

    expect(
      find.text("Couldn't save — changes may be lost if the app closes."),
      findsOneWidget,
    );
  });

  testWidgets('shows a SnackBar when stored data was recovered',
      (tester) async {
    repo = InMemoryLoomRepository(recovered: true);
    await pumpLoaded(tester);

    expect(
      find.text(
          "Saved data couldn't be read. A backup was kept and Loom started fresh."),
      findsOneWidget,
    );
    expect(find.text(emptyText), findsOneWidget);
  });

  testWidgets('load error offers Retry', (tester) async {
    repo.failNextLoadWith = Exception('storage unavailable');
    await pumpLoaded(tester);
    // Riverpod 3 also reports provider errors to the zone; collect it so it
    // doesn't fail the test. The behaviour under test is the error view.
    tester.takeException();

    expect(find.text("Couldn't load your looms"), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text(emptyText), findsOneWidget);
  });
}
