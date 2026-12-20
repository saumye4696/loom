import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loom/live_activity/live_activity_bridge.dart';
import 'package:loom/models/loom.dart';
import 'package:loom/providers/clock.dart';
import 'package:loom/providers/live_activity_sync.dart';
import 'package:loom/providers/looms_notifier.dart';

import '../helpers/fakes.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 20, 9);
  late FakeClock clock;
  late InMemoryLoomRepository repo;
  late FakeLiveActivityBridge bridge;

  setUp(() {
    clock = FakeClock(t0);
    repo = InMemoryLoomRepository();
    bridge = FakeLiveActivityBridge();
  });

  ProviderContainer makeContainer() {
    final container = ProviderContainer.test(
      overrides: [
        clockProvider.overrideWithValue(clock.call),
        loomRepositoryProvider.overrideWithValue(repo),
        liveActivityBridgeProvider.overrideWithValue(bridge),
      ],
    );
    container.read(liveActivitySyncProvider);
    return container;
  }

  Loom running(String id, String name) =>
      Loom(id: id, name: name, createdAt: t0).start(t0);

  RunningLoom sync(String id, String name) =>
      RunningLoom(id: id, name: name, effectiveStart: t0);

  test('syncs once after load', () async {
    repo = InMemoryLoomRepository(initial: [running('a', 'Deep work')]);
    final container = makeContainer();
    await container.read(loomsProvider.future);

    expect(bridge.syncs, [
      [sync('a', 'Deep work')],
    ]);
  });

  test('does not sync while loading', () async {
    final container = makeContainer();
    expect(container.read(loomsProvider).isLoading, isTrue);
    expect(bridge.syncs, isEmpty);
    await container.read(loomsProvider.future);
  });

  test('start, pause, rename, reset and delete each re-sync', () async {
    repo = InMemoryLoomRepository(
      initial: [Loom(id: 'a', name: 'Deep work', createdAt: t0)],
    );
    final container = makeContainer();
    await container.read(loomsProvider.future);
    final notifier = container.read(loomsProvider.notifier);
    bridge.syncs.clear();

    await notifier.start('a');
    expect(bridge.syncs.last, [sync('a', 'Deep work')]);

    await notifier.rename('a', 'Writing');
    expect(bridge.syncs.last, [sync('a', 'Writing')]);

    await notifier.pause('a');
    expect(bridge.syncs.last, isEmpty);

    await notifier.start('a');
    await notifier.reset('a');
    expect(bridge.syncs.last, isEmpty);

    await notifier.start('a');
    expect(bridge.syncs.last, isNotEmpty);
    await notifier.delete('a');
    expect(bridge.syncs.last, isEmpty);
  });

  test('reload re-syncs even when nothing changed', () async {
    repo = InMemoryLoomRepository(initial: [running('a', 'Deep work')]);
    final container = makeContainer();
    await container.read(loomsProvider.future);
    final before = bridge.syncs.length;

    await container.read(loomsProvider.notifier).reload();

    expect(bridge.syncs.length, before + 1);
    expect(bridge.syncs.last, [sync('a', 'Deep work')]);
  });

  test('external change reloads and re-syncs', () async {
    repo = InMemoryLoomRepository(initial: [running('a', 'Deep work')]);
    final container = makeContainer();
    await container.read(loomsProvider.future);

    repo.saved = [repo.saved.single.pause(t0.add(const Duration(minutes: 5)))];
    bridge.emitExternalChange();
    await pumpEventQueue();

    expect(
      container.read(loomsProvider).requireValue.single.isRunning,
      isFalse,
    );
    expect(bridge.syncs.last, isEmpty);
  });

  test('a bridge that throws leaves the app working', () async {
    repo = InMemoryLoomRepository(initial: [running('a', 'Deep work')]);
    final throwing = ThrowingLiveActivityBridge();
    final errors = <Object>[];
    await runZonedGuarded(() async {
      final container = ProviderContainer.test(
        overrides: [
          clockProvider.overrideWithValue(clock.call),
          loomRepositoryProvider.overrideWithValue(repo),
          liveActivityBridgeProvider.overrideWithValue(throwing),
        ],
      );
      container.read(liveActivitySyncProvider);
      final looms = await container.read(loomsProvider.future);
      throwing.emitExternalError();
      await container.read(loomsProvider.notifier).reload();
      await pumpEventQueue();
      expect(looms.single.name, 'Deep work');
    }, (e, _) => errors.add(e));

    expect(errors, isEmpty);
  });
}
