/// The most characters a loom name may have, after trimming.
const int maxLoomNameLength = 40;

/// Returns an error message if [name] is not a valid loom name, or `null` if
/// it is.
///
/// The name is trimmed first. Length is counted in Unicode code points, so an
/// emoji such as 🙂 counts as one character.
String? validateLoomName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return "Name can't be empty";
  if (trimmed.runes.length > maxLoomNameLength) {
    return 'Name must be $maxLoomNameLength characters or fewer';
  }
  return null;
}

/// One task's count-up stopwatch.
///
/// A loom never counts ticks. It stores the time banked from finished runs
/// ([accumulated]) and when the current run began ([startedAt]), and works
/// out the elapsed time from those whenever it is asked. That keeps it
/// correct while the app is in the background or has been killed.
///
/// Looms are immutable: every operation returns a new [Loom]. No method reads
/// the system clock; callers always pass `now` in.
class Loom {
  const Loom({
    required this.id,
    required this.name,
    required this.createdAt,
    this.accumulated = Duration.zero,
    this.startedAt,
  });

  final String id;
  final String name;

  /// When the loom was created, in UTC.
  final DateTime createdAt;

  /// Time banked from completed runs.
  final Duration accumulated;

  /// UTC start of the current run, or `null` while paused.
  final DateTime? startedAt;

  bool get isRunning => startedAt != null;

  /// Total time on this loom as of [now].
  Duration elapsedAt(DateTime now) {
    final start = startedAt;
    if (start == null) return accumulated;
    return accumulated + _nonNegative(now.difference(start));
  }

  /// Starts a run at [now]. Does nothing if the loom is already running.
  Loom start(DateTime now) => isRunning ? this : _with(startedAt: now);

  /// Ends the current run at [now] and banks it. Does nothing if paused.
  Loom pause(DateTime now) =>
      isRunning ? _with(accumulated: elapsedAt(now), startedAt: null) : this;

  /// Sets the loom back to zero and pauses it.
  Loom reset() => _with(accumulated: Duration.zero, startedAt: null);

  /// Returns a copy with [name]. A running loom keeps running.
  Loom rename(String name) => Loom(
        id: id,
        name: name,
        createdAt: createdAt,
        accumulated: accumulated,
        startedAt: startedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'accumulatedMs': accumulated.inMilliseconds,
        'startedAt': startedAt?.toUtc().toIso8601String(),
      };

  /// Reads a loom written by [toJson]. Throws if a field is missing or has the
  /// wrong type.
  factory Loom.fromJson(Map<String, dynamic> json) {
    final startedAt = json['startedAt'] as String?;
    return Loom(
      id: json['id'] as String,
      name: json['name'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      accumulated: Duration(milliseconds: json['accumulatedMs'] as int),
      startedAt: startedAt == null ? null : DateTime.parse(startedAt).toUtc(),
    );
  }

  // Copies with a new accumulated and/or startedAt. startedAt is passed
  // explicitly every time, because null is a meaningful value (paused).
  Loom _with({Duration? accumulated, required DateTime? startedAt}) => Loom(
        id: id,
        name: name,
        createdAt: createdAt,
        accumulated: accumulated ?? this.accumulated,
        startedAt: startedAt,
      );

  static Duration _nonNegative(Duration d) => d.isNegative ? Duration.zero : d;

  @override
  bool operator ==(Object other) =>
      other is Loom &&
      other.id == id &&
      other.name == name &&
      other.createdAt == createdAt &&
      other.accumulated == accumulated &&
      other.startedAt == startedAt;

  @override
  int get hashCode => Object.hash(id, name, createdAt, accumulated, startedAt);

  @override
  String toString() =>
      'Loom($name, accumulated: $accumulated, startedAt: $startedAt)';
}
