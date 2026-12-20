import '../models/loom.dart';

/// A running loom as iOS needs to see it for a Live Activity.
///
/// [effectiveStart] is `startedAt - accumulated`: the moment the loom would
/// have started if it had never been paused, so a count-up from it shows the
/// total time.
class RunningLoom {
  const RunningLoom({
    required this.id,
    required this.name,
    required this.effectiveStart,
  });

  final String id;
  final String name;
  final DateTime effectiveStart;

  /// The shape sent over the `loom/live_activities` channel.
  Map<String, Object> toChannel() => {
        'id': id,
        'name': name,
        'effectiveStartMs': effectiveStart.millisecondsSinceEpoch,
      };

  @override
  bool operator ==(Object other) =>
      other is RunningLoom &&
      other.id == id &&
      other.name == name &&
      other.effectiveStart == effectiveStart;

  @override
  int get hashCode => Object.hash(id, name, effectiveStart);

  @override
  String toString() => 'RunningLoom($name, effectiveStart: $effectiveStart)';
}

/// The running looms in [looms], most recently started first.
List<RunningLoom> runningLooms(List<Loom> looms) {
  final running = looms.where((l) => l.isRunning).toList()
    ..sort((a, b) => b.startedAt!.compareTo(a.startedAt!));
  return [
    for (final l in running)
      RunningLoom(
        id: l.id,
        name: l.name,
        effectiveStart: l.startedAt!.subtract(l.accumulated),
      ),
  ];
}

/// The link between Flutter and iOS Live Activities.
abstract interface class LiveActivityBridge {
  /// Tells iOS which looms are running. Idempotent: iOS makes its Live
  /// Activities match [running].
  Future<void> sync(List<RunningLoom> running);

  /// Fires when iOS changed the saved looms outside Flutter (for example, a
  /// Pause tapped on the Lock Screen).
  Stream<void> get externalChanges;
}

/// A bridge that does nothing, for platforms without Live Activities.
class NoopLiveActivityBridge implements LiveActivityBridge {
  const NoopLiveActivityBridge();

  @override
  Future<void> sync(List<RunningLoom> running) async {}

  @override
  Stream<void> get externalChanges => const Stream.empty();
}
