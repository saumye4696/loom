import 'package:flutter_test/flutter_test.dart';
import 'package:loom/live_activity/live_activity_bridge.dart';
import 'package:loom/models/loom.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 20, 9);

  Loom loom(String id, {Duration accumulated = Duration.zero, DateTime? startedAt}) =>
      Loom(
        id: id,
        name: 'Loom $id',
        createdAt: t0,
        accumulated: accumulated,
        startedAt: startedAt,
      );

  test('runningLooms skips paused looms', () {
    final result = runningLooms([loom('a', startedAt: t0), loom('b')]);
    expect(result, hasLength(1));
    expect(result.single.id, 'a');
  });

  test('runningLooms computes effectiveStart', () {
    final result = runningLooms([
      loom('a', startedAt: t0, accumulated: const Duration(minutes: 5)),
    ]);
    expect(result.single.effectiveStart, t0.subtract(const Duration(minutes: 5)));
  });

  test('runningLooms orders most recently started first', () {
    final result = runningLooms([
      loom('a', startedAt: t0),
      loom('b', startedAt: t0.add(const Duration(minutes: 1))),
    ]);
    expect(result.map((r) => r.id), ['b', 'a']);
  });

  test('toChannel encodes milliseconds', () {
    final running = RunningLoom(
      id: 'a',
      name: 'Loom a',
      effectiveStart: t0.subtract(const Duration(minutes: 5)),
    );
    expect(running.toChannel(), {
      'id': 'a',
      'name': 'Loom a',
      'effectiveStartMs':
          t0.subtract(const Duration(minutes: 5)).millisecondsSinceEpoch,
    });
  });
}
