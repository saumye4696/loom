import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:loom/models/loom.dart';

void main() {
  final t0 = DateTime.utc(2026, 11, 3, 9);

  Loom paused({Duration accumulated = Duration.zero, String name = 'Deep work'}) =>
      Loom(id: 'a', name: name, createdAt: t0, accumulated: accumulated);

  group('elapsedAt', () {
    test('a paused loom reports its accumulated time', () {
      final loom = paused(accumulated: const Duration(minutes: 5));
      expect(loom.elapsedAt(t0.add(const Duration(hours: 1))),
          const Duration(minutes: 5));
    });

    test('a running loom adds the current run', () {
      final loom = paused(accumulated: const Duration(minutes: 5)).start(t0);
      expect(loom.elapsedAt(t0.add(const Duration(seconds: 90))),
          const Duration(minutes: 5, seconds: 90));
    });

    test('a run that appears to end before it started counts as zero', () {
      final loom = paused(accumulated: const Duration(minutes: 5)).start(t0);
      expect(loom.elapsedAt(t0.subtract(const Duration(minutes: 1))),
          const Duration(minutes: 5));
    });
  });

  group('start', () {
    test('records the start time', () {
      final loom = paused().start(t0);
      expect(loom.isRunning, isTrue);
      expect(loom.startedAt, t0);
    });

    test('start is idempotent', () {
      final running = paused().start(t0);
      expect(running.start(t0.add(const Duration(hours: 1))), running);
    });
  });

  group('pause', () {
    test('banks the current run', () {
      final loom = paused(accumulated: const Duration(minutes: 5))
          .start(t0)
          .pause(t0.add(const Duration(seconds: 90)));
      expect(loom.isRunning, isFalse);
      expect(loom.startedAt, isNull);
      expect(loom.accumulated, const Duration(minutes: 5, seconds: 90));
    });

    test('pausing a paused loom changes nothing', () {
      final loom = paused(accumulated: const Duration(minutes: 5));
      expect(loom.pause(t0.add(const Duration(hours: 1))), loom);
    });

    test('a backwards clock banks zero', () {
      final loom = paused(accumulated: const Duration(minutes: 5))
          .start(t0)
          .pause(t0.subtract(const Duration(minutes: 1)));
      expect(loom.accumulated, const Duration(minutes: 5));
      expect(loom.isRunning, isFalse);
    });
  });

  group('reset', () {
    test('sets a paused loom to zero', () {
      final loom = paused(accumulated: const Duration(minutes: 5)).reset();
      expect(loom.accumulated, Duration.zero);
      expect(loom.isRunning, isFalse);
    });

    test('sets a running loom to zero and pauses it', () {
      final loom =
          paused(accumulated: const Duration(minutes: 5)).start(t0).reset();
      expect(loom.accumulated, Duration.zero);
      expect(loom.isRunning, isFalse);
      expect(loom.elapsedAt(t0.add(const Duration(hours: 1))), Duration.zero);
    });

    test('keeps id, name and createdAt', () {
      final loom = paused(accumulated: const Duration(minutes: 5)).reset();
      expect(loom.id, 'a');
      expect(loom.name, 'Deep work');
      expect(loom.createdAt, t0);
    });
  });

  group('rename', () {
    test('changes the name and keeps the loom running', () {
      final loom = paused().start(t0).rename('Reading');
      expect(loom.name, 'Reading');
      expect(loom.isRunning, isTrue);
      expect(loom.startedAt, t0);
    });
  });

  group('JSON', () {
    test('writes the documented fields', () {
      expect(paused(accumulated: const Duration(minutes: 5)).toJson(), {
        'id': 'a',
        'name': 'Deep work',
        'createdAt': '2026-11-03T09:00:00.000Z',
        'accumulatedMs': 300000,
        'startedAt': null,
      });
    });

    test('round-trips a paused loom', () {
      final loom = paused(accumulated: const Duration(minutes: 5));
      expect(_roundTrip(loom), loom);
    });

    test('round-trips a running loom with a non-ASCII name', () {
      final loom = paused(
        name: 'Écriture ✍️',
        accumulated: const Duration(seconds: 42),
      ).start(t0.add(const Duration(minutes: 3)));
      final restored = _roundTrip(loom);
      expect(restored, loom);
      expect(restored.startedAt!.isUtc, isTrue);
    });

    test('fromJson rejects a missing field', () {
      expect(() => Loom.fromJson(<String, dynamic>{'id': 'a'}), throwsA(anything));
    });
  });

  group('validateLoomName', () {
    test('rejects an empty name', () {
      expect(validateLoomName(''), isNotNull);
    });

    test('rejects a whitespace-only name', () {
      expect(validateLoomName('   '), isNotNull);
    });

    test('accepts 40 characters', () {
      expect(validateLoomName('a' * 40), isNull);
    });

    test('rejects 41 characters', () {
      expect(validateLoomName('a' * 41), isNotNull);
    });

    test('ignores surrounding whitespace when counting', () {
      expect(validateLoomName(' ${'a' * 40} '), isNull);
    });

    test('counts an emoji as one character', () {
      expect(validateLoomName('🙂' * 40), isNull);
      expect(validateLoomName('🙂' * 41), isNotNull);
    });
  });
}

Loom _roundTrip(Loom loom) => Loom.fromJson(
    jsonDecode(jsonEncode(loom.toJson())) as Map<String, dynamic>);
