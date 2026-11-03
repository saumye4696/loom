import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loom/providers/clock.dart';

/// Emits the current time immediately and then once a second.
///
/// It exists only to repaint running stopwatches; nothing is saved on a tick.
/// Only running loom cards watch it, so when nothing is running nobody is
/// listening, auto-dispose cancels the stream, and the app does no periodic
/// work at all.
final tickerProvider = StreamProvider.autoDispose<DateTime>((ref) async* {
  final clock = ref.watch(clockProvider);
  yield clock();
  yield* Stream<DateTime>.periodic(const Duration(seconds: 1), (_) => clock());
});
