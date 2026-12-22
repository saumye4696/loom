import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loom/data/loom_repository.dart';
import 'package:loom/models/loom.dart';
import 'package:loom/providers/clock.dart';
import 'package:loom/providers/looms_notifier.dart';
import 'package:loom/providers/storage_notice.dart';

import '../helpers/fakes.dart';

void main() {
  final t0 = DateTime.utc(2026, 11, 3, 9);
  late FakeClock clock;
  late InMemoryLoomRepository repo;

  setUp(() {
    clock = FakeClock(t0);
    repo = InMemoryLoomRepository();
  });

  ProviderContainer makeContainer() => ProviderContainer.test(
    overrides: [
      clockProvider.overrideWithValue(clock.call),
      loomRepositoryProvider.overrideWithValue(repo),
    ],
  );

  /// Creates a container and waits for the first load.
  Future<(ProviderContainer, LoomsNotifier)> loaded() async {
    final container = makeContainer();
    await container.read(loomsProvider.future);
    return (container, container.read(loomsProvider.notifier));
  }

  List<Loom> looms(ProviderContainer container) =>
      container.read(loomsProvider).requireValue;

  test('build loads looms from the repository', () async {
    final stored = [Loom(id: 'a', name: 'Deep work', createdAt: t0)];
    repo = InMemoryLoomRepository(initial: stored);

    final (container, _) = await loaded();

    expect(looms(container), stored);
    expect(container.read(storageNoticeProvider), isNull);
  });

  test('build shows a notice when stored data was recovered', () async {
    repo = InMemoryLoomRepository(recovered: true);

    final (container, _) = await loaded();

    expect(looms(container), isEmpty);
    expect(
      container.read(storageNoticeProvider),
      StorageNotice.recoveredFromUnreadableData,
    );
  });

  test('add appends a paused loom with a trimmed name and saves it', () async {
    final (container, notifier) = await loaded();

    await notifier.add('  Deep work  ');

    final loom = looms(container).single;
    expect(loom.name, 'Deep work');
    expect(loom.createdAt, t0);
    expect(loom.accumulated, Duration.zero);
    expect(loom.isRunning, isFalse);
    expect(loom.id, isNotEmpty);
    expect(repo.saved, looms(container));
  });

  test('add keeps creation order', () async {
    final (container, notifier) = await loaded();

    await notifier.add('First');
    clock.advance(const Duration(seconds: 1));
    await notifier.add('Second');

    expect(looms(container).map((l) => l.name), ['First', 'Second']);
    expect(looms(container).first.id, isNot(looms(container).last.id));
  });

  test('add rejects an invalid name without saving', () async {
    final (container, notifier) = await loaded();

    expect(() => notifier.add('   '), throwsArgumentError);
    expect(() => notifier.add('a' * 41), throwsArgumentError);
    expect(looms(container), isEmpty);
    expect(repo.saveCount, 0);
  });

  test('start then pause banks the elapsed time', () async {
    final (container, notifier) = await loaded();
    await notifier.add('Deep work');
    final id = looms(container).single.id;

    await notifier.start(id);
    expect(looms(container).single.isRunning, isTrue);
    clock.advance(const Duration(seconds: 90));
    await notifier.pause(id);

    final loom = looms(container).single;
    expect(loom.isRunning, isFalse);
    expect(loom.accumulated, const Duration(seconds: 90));
    expect(repo.saved, [loom]);
  });

  test('start on a running loom keeps the original start time', () async {
    final (container, notifier) = await loaded();
    await notifier.add('Deep work');
    final id = looms(container).single.id;

    await notifier.start(id);
    clock.advance(const Duration(minutes: 5));
    await notifier.start(id);

    expect(looms(container).single.startedAt, t0);
  });

  test('several looms can run at the same time', () async {
    final (container, notifier) = await loaded();
    await notifier.add('A');
    await notifier.add('B');
    final [a, b] = looms(container);

    await notifier.start(a.id);
    clock.advance(const Duration(minutes: 1));
    await notifier.start(b.id);
    clock.advance(const Duration(minutes: 1));

    final [runningA, runningB] = looms(container);
    expect(runningA.isRunning, isTrue);
    expect(runningB.isRunning, isTrue);
    expect(runningA.elapsedAt(clock.now), const Duration(minutes: 2));
    expect(runningB.elapsedAt(clock.now), const Duration(minutes: 1));
  });

  test('reset sets a running loom to zero and pauses it', () async {
    final (container, notifier) = await loaded();
    await notifier.add('Deep work');
    final id = looms(container).single.id;
    await notifier.start(id);
    clock.advance(const Duration(minutes: 10));

    await notifier.reset(id);

    final loom = looms(container).single;
    expect(loom.isRunning, isFalse);
    expect(loom.accumulated, Duration.zero);
    expect(repo.saved, [loom]);
  });

  test('rename keeps the loom running and rejects invalid names', () async {
    final (container, notifier) = await loaded();
    await notifier.add('Deep work');
    final id = looms(container).single.id;
    await notifier.start(id);

    await notifier.rename(id, ' Reading ');

    expect(looms(container).single.name, 'Reading');
    expect(looms(container).single.isRunning, isTrue);
    expect(() => notifier.rename(id, ''), throwsArgumentError);
    expect(looms(container).single.name, 'Reading');
  });

  test('delete removes the loom', () async {
    final (container, notifier) = await loaded();
    await notifier.add('A');
    await notifier.add('B');
    final a = looms(container).first;

    await notifier.delete(a.id);

    expect(looms(container).map((l) => l.name), ['B']);
    expect(repo.saved.map((l) => l.name), ['B']);
  });

  test('actions on an unknown id do nothing and do not save', () async {
    final (container, notifier) = await loaded();
    await notifier.add('A');
    final before = looms(container);
    final saves = repo.saveCount;

    await notifier.start('missing');
    await notifier.pause('missing');
    await notifier.reset('missing');
    await notifier.rename('missing', 'B');
    await notifier.delete('missing');

    expect(looms(container), before);
    expect(repo.saveCount, saves);
  });

  test('saves run in order', () async {
    final gated = _GatedRepository();
    repo = gated;
    final (container, notifier) = await loaded();

    final first = notifier.add('A'); // its save waits on the gate
    final second = notifier.add('B');
    await Future<void>.delayed(Duration.zero);
    expect(gated.completed, isEmpty);

    gated.gate.complete();
    await Future.wait([first, second]);

    expect(gated.completed, [0, 1]);
    expect(gated.saved, looms(container));
    expect(gated.saved, hasLength(2));
  });

  test('a failed save shows a notice and later saves still run', () async {
    final (container, notifier) = await loaded();
    repo.failNextSaveWith = Exception('disk full');

    await notifier.add('A');

    expect(container.read(storageNoticeProvider), StorageNotice.saveFailed);
    expect(looms(container).single.name, 'A');
    expect(repo.saved, isEmpty);

    await notifier.add('B');

    expect(repo.saved.map((l) => l.name), ['A', 'B']);
  });

  test('a running loom keeps counting across a reload', () async {
    final (first, notifier) = await loaded();
    await notifier.add('Deep work');
    await notifier.start(looms(first).single.id);

    clock.advance(const Duration(hours: 1));
    final (second, _) = await loaded();

    final loom = looms(second).single;
    expect(loom.isRunning, isTrue);
    expect(loom.elapsedAt(clock.now), const Duration(hours: 1));
  });

  test('actions before the first load throw StateError', () {
    final container = makeContainer();
    final notifier = container.read(loomsProvider.notifier);

    expect(() => notifier.start('a'), throwsStateError);
  });

  group('reload', () {
    test('reload picks up a change made outside the app', () async {
      final running = Loom(id: 'a', name: 'Deep work', createdAt: t0).start(t0);
      repo = InMemoryLoomRepository(initial: [running]);
      final (container, notifier) = await loaded();

      final paused = running.pause(t0.add(const Duration(minutes: 5)));
      repo.saved = [paused];
      await notifier.reload();

      expect(looms(container), [paused]);
    });

    test('reload never shows loading', () async {
      final (container, notifier) = await loaded();
      final seen = <AsyncValue<List<Loom>>>[];
      container.listen(loomsProvider, (_, next) => seen.add(next));

      repo.saved = [Loom(id: 'a', name: 'New', createdAt: t0)];
      await notifier.reload();

      expect(seen, isNotEmpty);
      expect(seen.any((state) => state.isLoading), isFalse);
    });

    test('reload waits for queued saves', () async {
      final gated = _OrderedGateRepository(
        initial: [Loom(id: 'a', name: 'Deep work', createdAt: t0)],
      );
      repo = gated;
      final (container, notifier) = await loaded();
      gated.calls.clear();
      // Outside the app, the loom is paused right after the app's save lands.
      final pausedAt = t0.add(const Duration(minutes: 5));
      gated.onSaveDone = () =>
          gated.saved = [gated.saved.single.pause(pausedAt)];

      final started = notifier.start('a');
      await Future<void>.delayed(Duration.zero);
      final reloaded = notifier.reload();
      await Future<void>.delayed(Duration.zero);
      expect(gated.calls, ['save']);

      gated.gate.complete();
      await started;
      await reloaded;

      expect(gated.calls, ['save', 'load']);
      expect(looms(container).single.isRunning, isFalse);
      expect(looms(container).single.accumulated, const Duration(minutes: 5));
      expect(looms(container), gated.saved);
      expect(gated.saved.single.isRunning, isFalse);
    });

    test('an action during a reload is not overwritten by it', () async {
      final gated = _OrderedGateRepository(
        initial: [Loom(id: 'a', name: 'Deep work', createdAt: t0)],
        gateSaves: false,
      );
      repo = gated;
      final (container, notifier) = await loaded();

      final loadGate = Completer<void>();
      gated.loadGate = loadGate;
      final reloaded = notifier.reload();
      await Future<void>.delayed(Duration.zero);

      // The in-app action is requested while the reload's load is pending;
      // it waits for the reload, then applies to the reloaded list.
      final renamed = notifier.rename('a', 'Renamed');
      loadGate.complete();
      await reloaded;
      await renamed;

      expect(looms(container).single.name, 'Renamed');
      expect(gated.saved.single.name, 'Renamed');
    });

    test('an action waits for a reload, so a Lock Screen pause survives',
        () async {
      final a = Loom(id: 'a', name: 'A', createdAt: t0).start(t0);
      final gated = _OrderedGateRepository(initial: [a], gateSaves: false);
      repo = gated;
      final (container, notifier) = await loaded();

      // Outside the app, A is paused; the reload is still loading.
      final pausedA = a.pause(t0.add(const Duration(minutes: 5)));
      gated.saved = [pausedA];
      final loadGate = Completer<void>();
      gated.loadGate = loadGate;
      final reloaded = notifier.reload();
      await Future<void>.delayed(Duration.zero);

      // The user taps an action before the reload finishes.
      final added = notifier.add('B');
      await Future<void>.delayed(Duration.zero);
      loadGate.complete();
      await reloaded;
      await added;

      expect(looms(container).map((l) => l.name), ['A', 'B']);
      expect(looms(container).first, pausedA);
      expect(gated.saved.first, pausedA);
      expect(gated.saved.length, 2);
    });

    test('reload keeps state when load fails', () async {
      final stored = [Loom(id: 'a', name: 'Deep work', createdAt: t0)];
      repo = InMemoryLoomRepository(initial: stored);
      final (container, notifier) = await loaded();

      repo.failNextLoadWith = Exception('boom');
      await notifier.reload();

      expect(looms(container), stored);
      expect(container.read(loomsProvider).hasError, isFalse);
      expect(container.read(storageNoticeProvider), isNull);
    });
  });
}

/// Holds every save until [gate] completes (unless [gateSaves] is false),
/// holds one load on [loadGate] after reading, and records the order of calls.
class _OrderedGateRepository extends InMemoryLoomRepository {
  _OrderedGateRepository({super.initial, bool gateSaves = true}) {
    if (!gateSaves) gate.complete();
  }

  final gate = Completer<void>();
  final calls = <String>[];

  /// If set, the next load reads storage, then waits for this before returning.
  Completer<void>? loadGate;

  /// Runs after each save has been stored.
  void Function()? onSaveDone;

  @override
  Future<LoadResult> load() async {
    calls.add('load');
    final result = await super.load();
    final held = loadGate;
    loadGate = null;
    if (held != null) await held.future;
    return result;
  }

  @override
  Future<void> save(List<Loom> looms) async {
    calls.add('save');
    await gate.future;
    await super.save(looms);
    onSaveDone?.call();
  }
}

/// Holds its first save until [gate] completes, and records the order in
/// which saves finish.
class _GatedRepository extends InMemoryLoomRepository {
  final gate = Completer<void>();
  final completed = <int>[];
  int _calls = 0;

  @override
  Future<void> save(List<Loom> looms) async {
    final call = _calls++;
    if (call == 0) await gate.future;
    await super.save(looms);
    completed.add(call);
  }
}
