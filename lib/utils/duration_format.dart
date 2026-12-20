/// Formats [elapsed] as `H:MM:SS`, e.g. `0:04:07` or `125:00:01`.
///
/// Hours have no upper limit, sub-second time is truncated, and a negative
/// duration is shown as `0:00:00`.
String formatElapsed(Duration elapsed) {
  final totalSeconds = elapsed.isNegative ? 0 : elapsed.inSeconds;
  final hours = totalSeconds ~/ Duration.secondsPerHour;
  final minutes =
      (totalSeconds % Duration.secondsPerHour) ~/ Duration.secondsPerMinute;
  final seconds = totalSeconds % Duration.secondsPerMinute;
  return '$hours:${_twoDigits(minutes)}:${_twoDigits(seconds)}';
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');
