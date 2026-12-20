import 'package:loom/models/loom.dart';

/// The header's one-line summary, e.g. `2 running · 4 looms`.
///
/// Empty when there are no looms; the running count is left out when
/// nothing is running.
String loomSummary(List<Loom> looms) {
  if (looms.isEmpty) return '';
  final total = '${looms.length} ${looms.length == 1 ? 'loom' : 'looms'}';
  final running = looms.where((loom) => loom.isRunning).length;
  return running == 0 ? total : '$running running · $total';
}
