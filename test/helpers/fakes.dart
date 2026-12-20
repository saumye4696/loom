import 'dart:async';

import 'package:loom/data/loom_repository.dart';
import 'package:loom/live_activity/live_activity_bridge.dart';
import 'package:loom/models/loom.dart';

/// A clock that only moves when the test says so.
class FakeClock {
  FakeClock(this.now);

  DateTime now;

  DateTime call() => now;

  void advance(Duration duration) => now = now.add(duration);
}

/// A [LoomRepository] that keeps everything in memory and can be told to
/// fail once.
class InMemoryLoomRepository implements LoomRepository {
  InMemoryLoomRepository({
    List<Loom> initial = const [],
    this.recovered = false,
  }) : saved = List.of(initial);

  /// What the last successful save wrote.
  List<Loom> saved;

  /// Number of save calls, including failed ones.
  int saveCount = 0;

  /// Reported by the next load as `recoveredFromUnreadableData`, then cleared.
  bool recovered;

  /// If set, the next load throws this, then it is cleared.
  Object? failNextLoadWith;

  /// If set, the next save throws this, then it is cleared.
  Object? failNextSaveWith;

  @override
  Future<LoadResult> load() async {
    final error = failNextLoadWith;
    if (error != null) {
      failNextLoadWith = null;
      throw error;
    }
    final result = LoadResult(
      List.of(saved),
      recoveredFromUnreadableData: recovered,
    );
    recovered = false;
    return result;
  }

  @override
  Future<void> save(List<Loom> looms) async {
    saveCount++;
    final error = failNextSaveWith;
    if (error != null) {
      failNextSaveWith = null;
      throw error;
    }
    saved = List.of(looms);
  }
}

/// A [LiveActivityBridge] that records every sync and emits external changes
/// when the test says so.
class FakeLiveActivityBridge implements LiveActivityBridge {
  /// Every list passed to [sync], in order.
  final List<List<RunningLoom>> syncs = [];

  final StreamController<void> _external = StreamController<void>.broadcast();

  @override
  Future<void> sync(List<RunningLoom> running) async => syncs.add(running);

  @override
  Stream<void> get externalChanges => _external.stream;

  void emitExternalChange() => _external.add(null);
}

/// A [LiveActivityBridge] whose sync throws and whose stream can error.
class ThrowingLiveActivityBridge implements LiveActivityBridge {
  final StreamController<void> _external = StreamController<void>.broadcast();

  @override
  Future<void> sync(List<RunningLoom> running) async =>
      throw StateError('sync failed');

  @override
  Stream<void> get externalChanges => _external.stream;

  void emitExternalError() => _external.addError(StateError('stream failed'));
}
