import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loom/live_activity/live_activity_bridge.dart';
import 'package:loom/live_activity/method_channel_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('loom/live_activities');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final t0 = DateTime.utc(2026, 12, 20, 9);

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('sync sends id, name and effectiveStartMs', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    final bridge = MethodChannelLiveActivityBridge();

    await bridge.sync([
      RunningLoom(id: 'a', name: 'Deep work', effectiveStart: t0),
    ]);

    expect(calls, hasLength(1));
    expect(calls.single.method, 'sync');
    expect(calls.single.arguments, [
      {
        'id': 'a',
        'name': 'Deep work',
        'effectiveStartMs': t0.millisecondsSinceEpoch,
      },
    ]);
  });

  test('sync ignores PlatformException', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'boom');
    });
    final bridge = MethodChannelLiveActivityBridge();

    await bridge.sync([]);
  });

  test('sync ignores a missing plugin', () async {
    final bridge = MethodChannelLiveActivityBridge();

    await bridge.sync([]);
  });

  test('loomsChangedExternally emits on externalChanges', () async {
    final bridge = MethodChannelLiveActivityBridge();
    var emitted = 0;
    final sub = bridge.externalChanges.listen((_) => emitted++);

    await messenger.handlePlatformMessage(
      'loom/live_activities',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('loomsChangedExternally'),
      ),
      (_) {},
    );
    await pumpEventQueue();

    expect(emitted, 1);
    await sub.cancel();
  });
}
