import 'dart:async';

import 'package:flutter/services.dart';

import 'live_activity_bridge.dart';

/// Talks to the native iOS side over the `loom/live_activities` channel.
///
/// Failures are swallowed: a Live Activity problem must never break the app,
/// and until the Swift side exists the channel has no handler at all.
class MethodChannelLiveActivityBridge implements LiveActivityBridge {
  MethodChannelLiveActivityBridge({
    MethodChannel channel = const MethodChannel('loom/live_activities'),
  }) : _channel = channel {
    _channel.setMethodCallHandler(_onCall);
  }

  final MethodChannel _channel;
  final StreamController<void> _external = StreamController<void>.broadcast();

  Future<dynamic> _onCall(MethodCall call) async {
    if (call.method == 'loomsChangedExternally') {
      _external.add(null);
    }
    return null;
  }

  @override
  Future<void> sync(List<RunningLoom> running) async {
    try {
      await _channel.invokeMethod<void>('sync', [
        for (final r in running) r.toChannel(),
      ]);
    } on PlatformException {
      // Live Activities are best-effort.
    } on MissingPluginException {
      // No native handler yet (or not on iOS).
    }
  }

  @override
  Stream<void> get externalChanges => _external.stream;
}
