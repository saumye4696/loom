import 'package:flutter_test/flutter_test.dart';
import 'package:loom/utils/duration_format.dart';

void main() {
  group('formatElapsed', () {
    test('formats zero', () {
      expect(formatElapsed(Duration.zero), '0:00:00');
    });

    test('zero-pads minutes and seconds', () {
      expect(formatElapsed(const Duration(minutes: 4, seconds: 7)), '0:04:07');
    });

    test('shows hours', () {
      expect(
        formatElapsed(const Duration(hours: 1, minutes: 5, seconds: 9)),
        '1:05:09',
      );
    });

    test('hours are unbounded', () {
      expect(formatElapsed(const Duration(hours: 125, seconds: 1)), '125:00:01');
    });

    test('truncates sub-second time', () {
      expect(
        formatElapsed(const Duration(seconds: 59, milliseconds: 999)),
        '0:00:59',
      );
    });

    test('shows a negative duration as zero', () {
      expect(formatElapsed(const Duration(seconds: -5)), '0:00:00');
    });
  });
}
