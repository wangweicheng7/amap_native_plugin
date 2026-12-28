import 'package:amap_native_plugin/amap_native_plugin.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 测试目的：确保视角切换和朝向复位分别派发原生命令，不传入新的地图中心或缩放。
  // 测试条件：在同一地图控制器上切换到 2D 和 3D，再分别以立即复位和动画复位转回正北。
  // 预期结果：同一地图通道收到两个只带 is3D 的 setViewMode 调用以及分别发送 animated 为 false 和 true 的两次 resetBearing 调用。
  // 最近测试时间：2026-12-28 15:49:00 +0800
  // 测试基线：插件 HEAD 445fbc4，含本次未提交改动，macOS / Flutter 3.44.8 / Dart 3.12.2
  // 实际结果：通过
  test('view mode changes and a north reset send separate commands', () async {
    const channel = MethodChannel('amap_native_plugin/map_view_42');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final controller = AmapMapController(42);
    await controller.setViewMode(AmapViewMode.twoD);
    await controller.setViewMode(AmapViewMode.threeD);
    await controller.resetBearing();
    await controller.resetBearing(animated: true);

    expect(calls.map((call) => call.method), [
      'setViewMode',
      'setViewMode',
      'resetBearing',
      'resetBearing',
    ]);
    expect(calls.map((call) => call.arguments), [
      {'is3D': false},
      {'is3D': true},
      {'animated': false},
      {'animated': true},
    ]);
  });
}
