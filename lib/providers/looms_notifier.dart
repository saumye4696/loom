import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loom/data/loom_repository.dart';
import 'package:loom/data/shared_prefs_loom_repository.dart';
import 'package:loom/models/loom.dart';
import 'package:loom/providers/clock.dart';
import 'package:loom/providers/storage_notice.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Where looms are stored. Tests override this with an in-memory repository.
final loomRepositoryProvider = Provider<LoomRepository>(
  (ref) => SharedPrefsLoomRepository(SharedPreferencesAsync()),
);

/// The list of looms, in display order, plus every action on it.
final loomsProvider = AsyncNotifierProvider<LoomsNotifier, List<Loom>>(
  LoomsNotifier.new,
  // No automatic retry: the error view has its own Retry button.
  retry: (retryCount, error) => null,
);

class LoomsNotifier extends AsyncNotifier<List<Loom>> {
  /// Saves run one after another, so an older save can never finish after,
  /// and overwrite, a newer one.
  Future<void> _saveQueue = Future<void>.value();

  /// Counts [_commit] calls, so [reload] can tell an in-app action landed
  /// while it was waiting.
  int _commitCount = 0;

  /// The reload in flight, if any. Actions wait for it, so they apply to the
  /// freshly loaded list instead of saving a stale one over it.
  Future<void>? _reloading;

  @override
  Future<List<Loom>> build() async {
    final result = await ref.watch(loomRepositoryProvider).load();
    if (result.recoveredFromUnreadableData && ref.mounted) {
      ref
          .read(storageNoticeProvider.notifier)
          .show(StorageNotice.recoveredFromUnreadableData);
    }
    return result.looms;
  }

  /// Adds a new paused loom at the end of the list.
  ///
  /// Throws [ArgumentError] if [name] fails [validateLoomName].
  Future<void> add(String name) {
    final validName = _validName(name);
    final loom = Loom(
      id: const Uuid().v4(),
      name: validName,
      createdAt: _now(),
    );
    return _afterReload(() => _commit([..._current, loom]));
  }

  Future<void> start(String id) => _update(id, (loom) => loom.start(_now()));

  Future<void> pause(String id) => _update(id, (loom) => loom.pause(_now()));

  Future<void> reset(String id) => _update(id, (loom) => loom.reset());

  /// Throws [ArgumentError] if [name] fails [validateLoomName].
  Future<void> rename(String id, String name) {
    final validName = _validName(name);
    return _update(id, (loom) => loom.rename(validName));
  }

  Future<void> delete(String id) => _afterReload(() {
    final looms = _current;
    if (!looms.any((loom) => loom.id == id)) return Future<void>.value();
    return _commit([
      for (final loom in looms)
        if (loom.id != id) loom,
    ]);
  });

  /// Re-reads the looms from storage, for changes made outside the app (such
  /// as a pause from the Lock Screen).
  ///
  /// Waits for queued saves first, so an older save can't overwrite the
  /// change after this reload. Never shows a loading state; if the load
  /// fails, the current state stays and no notice is shown. Does nothing
  /// before the first load has completed.
  Future<void> reload() {
    final previous = _reloading;
    final run = previous == null ? _reload() : previous.then((_) => _reload());
    late final Future<void> tracked;
    tracked = run.whenComplete(() {
      if (identical(_reloading, tracked)) _reloading = null;
    });
    _reloading = tracked;
    return tracked;
  }

  /// Runs [action] now, or once the reload in flight has finished.
  Future<void> _afterReload(Future<void> Function() action) {
    final reloading = _reloading;
    if (reloading == null) return action();
    return reloading.then((_) => action());
  }

  Future<void> _reload() async {
    if (state.value == null) return;
    final repository = ref.read(loomRepositoryProvider);
    while (true) {
      final generation = _commitCount;
      try {
        await _saveQueue;
        final result = await repository.load();
        if (!ref.mounted) return;
        // An in-app action landed meanwhile: this list is stale and the
        // action's own save is already queued. Wait for it and load again.
        if (generation != _commitCount) continue;
        state = AsyncData(result.looms);
      } catch (_) {
        // Keep what is on screen.
      }
      return;
    }
  }

  /// The loaded list. Throws [StateError] before the first load completes.
  List<Loom> get _current {
    final looms = state.value;
    if (looms == null) {
      throw StateError('Looms have not finished loading yet.');
    }
    return looms;
  }

  DateTime _now() => ref.read(clockProvider)();

  String _validName(String name) {
    final error = validateLoomName(name);
    if (error != null) throw ArgumentError.value(name, 'name', error);
    return name.trim();
  }

  /// Applies [change] to the loom with [id]. Unknown ids are ignored.
  Future<void> _update(String id, Loom Function(Loom loom) change) =>
      _afterReload(() {
        final looms = _current;
        final index = looms.indexWhere((loom) => loom.id == id);
        if (index == -1) return Future<void>.value();
        final updated = [...looms];
        updated[index] = change(looms[index]);
        return _commit(updated);
      });

  /// Shows [looms] immediately, then queues a save of them.
  ///
  /// The returned future completes when that save has finished (or failed).
  Future<void> _commit(List<Loom> looms) {
    _commitCount++;
    state = AsyncData(looms);
    // Read dependencies now: the save may run after this notifier's ref has
    // been disposed, and a disposed ref must not be used.
    final repository = ref.read(loomRepositoryProvider);
    final notices = ref.read(storageNoticeProvider.notifier);
    _saveQueue = _saveQueue.then((_) async {
      try {
        await repository.save(looms);
      } catch (_) {
        notices.show(StorageNotice.saveFailed);
      }
    });
    return _saveQueue;
  }
}
