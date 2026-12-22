import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:loom/models/loom.dart';

// Shared with the Swift tests (ios/RunnerTests): both sides must produce the
// same `after` for each `before`.
void main() {
  final cases = (jsonDecode(
    File('test/fixtures/live_activity/pause_cases.json').readAsStringSync(),
  ) as List)
      .cast<Map<String, dynamic>>();

  // Compares looms as values, so date strings are compared as DateTimes.
  List<Loom> loomsOf(Map<String, dynamic> state) => [
        for (final l in state['looms'] as List)
          Loom.fromJson((l as Map).cast<String, dynamic>()),
      ];

  for (final c in cases) {
    final after = c['after'];
    if (c['dart'] != true || after == null) continue;
    test('pause fixture: ${c['name']}', () {
      final now = DateTime.parse(c['now'] as String).toUtc();
      final before = loomsOf((c['before'] as Map).cast<String, dynamic>());
      // Re-encode and re-read, as a save would: toJson drops sub-millisecond
      // time, which is what the fixtures expect.
      final result = loomsOf({
        'looms': [
          for (final l in before)
            (l.id == c['loomId'] ? l.pause(now) : l).toJson(),
        ],
      });
      expect(result, loomsOf((after as Map).cast<String, dynamic>()));
    });
  }
}
