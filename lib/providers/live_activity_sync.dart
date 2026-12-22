import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:loom/live_activity/live_activity_bridge.dart';
import 'package:loom/live_activity/method_channel_bridge.dart';
import 'package:loom/providers/looms_notifier.dart';

/// The link to iOS Live Activities: the channel bridge on iOS, a no-op
/// elsewhere.
final liveActivityBridgeProvider = Provider<LiveActivityBridge>((ref) {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
    return MethodChannelLiveActivityBridge();
  }
  return const NoopLiveActivityBridge();
});

/// Keeps Live Activities matching the running looms, and reloads when iOS
/// changes a loom behind the app's back (a Pause from the Lock Screen).
///
/// There is deliberately no de-duplication: [loomsProvider] only changes on
/// user actions and reloads, never on ticks, and syncing again after a reload
/// restarts an activity iOS ended after its ~8-hour limit.
final liveActivitySyncProvider = Provider<void>((ref) {
  final bridge = ref.watch(liveActivityBridgeProvider);

  ref.listen(loomsProvider, (previous, next) {
    if (next is AsyncData) {
      // A Live Activity failure must never surface as an unhandled error.
      unawaited(
        bridge.sync(runningLooms(next.requireValue)).catchError((Object _) {}),
      );
    }
  }, fireImmediately: true);

  final subscription = bridge.externalChanges.listen(
    (_) => unawaited(ref.read(loomsProvider.notifier).reload()),
    onError: (Object _) {},
  );
  ref.onDispose(subscription.cancel);
});
