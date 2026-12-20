import 'package:flutter_test/flutter_test.dart';
import 'package:loom/models/loom.dart';
import 'package:loom/utils/loom_summary.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 20, 9);
  Loom paused(String id) => Loom(id: id, name: id, createdAt: t0);
  Loom running(String id) => paused(id).start(t0);

  group('loomSummary', () {
    test('is empty when there are no looms', () {
      expect(loomSummary([]), '');
    });

    test('uses the singular for one loom', () {
      expect(loomSummary([paused('a')]), '1 loom');
    });

    test('counts paused looms', () {
      expect(loomSummary([paused('a'), paused('b'), paused('c'), paused('d')]),
          '4 looms');
    });

    test('leads with the running count when any loom runs', () {
      expect(
        loomSummary([running('a'), running('b'), paused('c'), paused('d')]),
        '2 running · 4 looms',
      );
    });

    test('handles one running loom out of one', () {
      expect(loomSummary([running('a')]), '1 running · 1 loom');
    });
  });
}
