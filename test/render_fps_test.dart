import 'package:amap_native_plugin/amap_native_plugin.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('amap_native_plugin/map_view_42');
  final controller = AmapMapController(42);
  final calls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('frame rate switches are scoped to the controller map', () async {
    await controller.setRenderFps(30);
    await controller.setRenderFps(60);
    expect(calls.map((call) => call.method), ['setRenderFps', 'setRenderFps']);
    expect(calls.map((call) => call.arguments), [
      {'fps': 30},
      {'fps': 60},
    ]);
  });

  test('unsupported frame rates never reach native code', () {
    for (final fps in [-1, 0, 15, 29, 31, 45, 59, 61, 120]) {
      expect(() => controller.setRenderFps(fps), throwsArgumentError);
    }
    expect(calls, isEmpty);
  });

  test('native failures are returned to the caller', () async {
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'map_disposed');
    });
    await expectLater(
      controller.setRenderFps(30),
      throwsA(
        isA<PlatformException>().having(
          (error) => error.code,
          'code',
          'map_disposed',
        ),
      ),
    );
  });
}
