import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loom/app.dart';
import 'package:loom/models/loom.dart';
import 'package:loom/providers/clock.dart';
import 'package:loom/providers/looms_notifier.dart';
import 'package:loom/providers/ticker.dart';
import 'package:loom/widgets/loom_card.dart';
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

  testWidgets('shows a progress bar, then the empty state', (tester) async {
    await pumpApp(tester);
    expect(find.byType(ShadProgress), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pumpAndSettle();

    expect(find.byType(ShadProgress), findsNothing);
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

  testWidgets('resuming reloads looms', (tester) async {
    repo = InMemoryLoomRepository(initial: [stored().start(t0)]);
    await pumpLoaded(tester);
    expect(find.text('1 running · 1 loom'), findsOneWidget);

    // Paused from outside the app, e.g. the Lock Screen.
    repo.saved = [repo.saved.single.pause(t0.add(const Duration(minutes: 5)))];
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();

    expect(find.text('1 loom'), findsOneWidget);
    expect(find.text('1 running · 1 loom'), findsNothing);
  });

  Future<void> openMore(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('More'));
    await tester.pumpAndSettle();
  }

  Future<void> chooseInSheet(WidgetTester tester, String row) async {
    await openMore(tester);
    await tester.tap(find.text(row));
    await tester.pumpAndSettle();
  }

  ShadButton button(WidgetTester tester, String label) =>
      tester.widget<ShadButton>(find.widgetWithText(ShadButton, label));

  testWidgets('adding a loom shows it paused at 0:00:00', (tester) async {
    await pumpLoaded(tester);

    await tester.tap(headerNewButton());
    await tester.pumpAndSettle();
    expect(find.text('Name the task you want to time.'), findsOneWidget);
    expect(find.text('Up to 40 characters.'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), '  Deep work ');
    await tester.pump();
    await tester.tap(find.widgetWithText(ShadButton, 'Create'));
    await tester.pumpAndSettle();

    expect(find.text('Deep work'), findsOneWidget);
    expect(find.text('0:00:00'), findsOneWidget);
    expect(find.bySemanticsLabel('Start'), findsOneWidget);
    expect(repo.saved.single.name, 'Deep work');
  });

  testWidgets('the name dialog blocks invalid names', (tester) async {
    await pumpLoaded(tester);
    await tester.tap(headerNewButton());
    await tester.pumpAndSettle();
    expect(button(tester, 'Create').onPressed, isNull);

    await tester.enterText(find.byType(EditableText), 'a' * 41);
    await tester.pump();

    expect(find.text('Name must be 40 characters or fewer'), findsOneWidget);
    expect(find.text('Up to 40 characters.'), findsNothing);
    expect(button(tester, 'Create').onPressed, isNull);

    await tester.tap(find.widgetWithText(ShadButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.text(emptyTitle), findsOneWidget);
    expect(repo.saveCount, 0);
  });

  testWidgets('the more sheet shows state and actions', (tester) async {
    repo = InMemoryLoomRepository(
      initial: [stored(accumulated: const Duration(minutes: 5))],
    );
    await pumpLoaded(tester);

    await openMore(tester);

    expect(find.text('Paused at 0:05:00'), findsOneWidget);
    expect(find.text('Rename'), findsOneWidget);
    expect(find.text('Reset to 0:00:00'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.byType(ShadSeparator), findsOneWidget);
    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('reset asks for confirmation', (tester) async {
    repo = InMemoryLoomRepository(
      initial: [stored(accumulated: const Duration(minutes: 5))],
    );
    await pumpLoaded(tester);

    await chooseInSheet(tester, 'Reset to 0:00:00');
    expect(find.text("Reset 'Deep work'?"), findsOneWidget);
    expect(find.text('The timer stops and goes back to 0:00:00.'),
        findsOneWidget);
    await tester.tap(find.widgetWithText(ShadButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('0:05:00'), findsOneWidget);

    await chooseInSheet(tester, 'Reset to 0:00:00');
    await tester.tap(find.widgetWithText(ShadButton, 'Reset'));
    await tester.pumpAndSettle();

    expect(find.text('0:00:00'), findsOneWidget);
    expect(repo.saved.single.accumulated, Duration.zero);
  });

  testWidgets('rename updates the card', (tester) async {
    repo = InMemoryLoomRepository(initial: [stored()]);
    await pumpLoaded(tester);

    await chooseInSheet(tester, 'Rename');
    expect(find.text('Rename loom'), findsOneWidget);
    expect(find.text("Pick a new name. The time on it doesn't change."),
        findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'Reading');
    await tester.pump();
    await tester.tap(find.widgetWithText(ShadButton, 'Save'));
    await tester.pumpAndSettle();

    expect(find.text('Reading'), findsOneWidget);
    expect(find.text('Deep work'), findsNothing);
    expect(repo.saved.single.name, 'Reading');
  });

  testWidgets('delete asks for confirmation and states the time',
      (tester) async {
    repo = InMemoryLoomRepository(initial: [stored().start(t0)]);
    await pumpLoaded(tester);
    final container =
        ProviderScope.containerOf(tester.element(find.byType(LoomCard)));
    expect(container.exists(tickerProvider), isTrue);
    clock.advance(const Duration(seconds: 90));

    await chooseInSheet(tester, 'Delete');
    expect(find.text("Delete 'Deep work'?"), findsOneWidget);
    expect(
      find.text("Its tracked time (0:01:30) will be lost. This can't be undone."),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(ShadButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text(emptyTitle), findsOneWidget);
    expect(repo.saved, isEmpty);
    expect(container.exists(tickerProvider), isFalse,
        reason: 'nothing is running, so the ticker should be disposed');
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

  group('on an iPhone-sized screen', () {
    setUp(() {});

    Future<void> phone(WidgetTester tester) async {
      tester.view.physicalSize = const Size(393 * 3, 852 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
    }

    testWidgets('secondary text uses the muted colour', (tester) async {
      await phone(tester);
      repo = InMemoryLoomRepository(initial: [stored().start(t0)]);
      await pumpLoaded(tester);

      final summary = tester.widget<Text>(find.text('1 running · 1 loom'));
      expect(summary.style?.color,
          const ShadZincColorScheme.light().mutedForeground);
    });

    testWidgets('an invalid name shows Create as disabled', (tester) async {
      await phone(tester);
      await pumpLoaded(tester);
      await tester.tap(headerNewButton());
      await tester.pumpAndSettle();

      expect(button(tester, 'Create').enabled, isFalse);
      await tester.enterText(find.byType(EditableText), 'Deep work');
      await tester.pump();
      expect(button(tester, 'Create').enabled, isTrue);
    });

    testWidgets('dialogs keep a margin and put the action on top',
        (tester) async {
      await phone(tester);
      repo = InMemoryLoomRepository(initial: [stored()]);
      await pumpLoaded(tester);

      await chooseInSheet(tester, 'Delete');

      // ShadDialog's own box fills the screen; the visible card sits inside.
      // With a 16-pt margin plus 24-pt padding the title starts at 40 pt
      // (24 pt when the card runs edge to edge).
      expect(tester.getTopLeft(find.text("Delete 'Deep work'?")).dx,
          moreOrLessEquals(40, epsilon: 1));
      expect(
        tester.getTopLeft(find.widgetWithText(ShadButton, 'Delete')).dy,
        lessThan(tester.getTopLeft(find.widgetWithText(ShadButton, 'Cancel')).dy),
      );
      expect(
        tester.getTopLeft(find.textContaining('Its tracked time')).dx,
        moreOrLessEquals(
            tester.getTopLeft(find.text("Delete 'Deep work'?")).dx,
            epsilon: 1),
      );
    });

    testWidgets('the sheet title is left-aligned', (tester) async {
      await phone(tester);
      repo = InMemoryLoomRepository(initial: [stored()]);
      await pumpLoaded(tester);

      await openMore(tester);

      final title = find.descendant(
          of: find.byType(ShadSheet), matching: find.text('Deep work'));
      // Where the first glyph starts inside the title's box: 0 when the
      // text is left-aligned, larger when centred.
      final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: title, matching: find.byType(RichText)));
      final firstGlyph = paragraph.getOffsetForCaret(
          const TextPosition(offset: 0), Rect.zero);
      expect(firstGlyph.dx, lessThan(1));
    });

    testWidgets('toasts span the screen width', (tester) async {
      await phone(tester);
      repo = InMemoryLoomRepository(recovered: true);
      await pumpLoaded(tester);

      expect(tester.getSize(find.byType(ShadToast)).width,
          greaterThanOrEqualTo(393 - 32 - 1));
    });
    testWidgets('the name dialog stays above the keyboard', (tester) async {
      await phone(tester);
      await pumpLoaded(tester);
      await tester.tap(headerNewButton());
      await tester.pumpAndSettle();

      // An iPhone keyboard with the suggestion bar is about 336 pt tall.
      tester.view.viewInsets = const FakeViewPadding(bottom: 336 * 3);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      const keyboardTop = 852 - 336;
      expect(tester.getBottomLeft(find.widgetWithText(ShadButton, 'Cancel')).dy,
          lessThanOrEqualTo(keyboardTop));
      expect(tester.getBottomLeft(find.widgetWithText(ShadButton, 'Create')).dy,
          lessThanOrEqualTo(keyboardTop));
    });
  });
}
