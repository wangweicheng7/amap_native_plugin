part of '../amap_native_plugin.dart';

typedef AmapCameraChangedCallback = void Function(AmapLatLng center);
typedef AmapMapTapCallback = void Function(AmapLatLng position);

/// The camera perspective and building display for an AMap view.
enum AmapViewMode { twoD, threeD }

class AmapMapController {
  AmapMapController(int mapId)
    : _channel = MethodChannel('amap_native_plugin/map_view_$mapId');

  final MethodChannel _channel;

  /// Sets the map's rendering target/limit on Android, iOS and HarmonyOS.
  ///
  /// SDK defaults are unchanged until this method is called. Only 30 and 60
  /// are supported; actual rendering may be lower because of SDK scheduling,
  /// visibility and device load.
  Future<void> setRenderFps(int fps) {
    if (fps != 30 && fps != 60) {
      throw ArgumentError.value(fps, 'fps', 'Must be 30 or 60.');
    }
    return _channel.invokeMethod<void>('setRenderFps', <String, Object?>{
      'fps': fps,
    });
  }

  /// Switches perspective on this map while preserving center, zoom and bearing.
  ///
  /// Two-dimensional mode disables tilt gestures. Building detail in 3D
  /// depends on the map data and zoom level. Native failures complete the
  /// returned future with a platform error.
  Future<void> setViewMode(AmapViewMode mode) {
    return _channel.invokeMethod<void>('setViewMode', <String, Object?>{
      'is3D': mode == AmapViewMode.threeD,
    });
  }

  /// Points this map north while preserving center, zoom and tilt.
  ///
  /// Set [animated] to transition using the native map animation. The future
  /// completes after dispatch and reports native failures as platform errors.
  Future<void> resetBearing({bool animated = false}) {
    return _channel.invokeMethod<void>('resetBearing', <String, Object?>{
      'animated': animated,
    });
  }

  Future<void> moveCamera({required AmapLatLng center, required double zoom}) {
    return _channel.invokeMethod<void>('moveCamera', <String, Object?>{
      'center': center.toJson(),
      'zoom': zoom,
    });
  }

  Future<void> fitAllOverlays({double padding = 48}) {
    return _channel.invokeMethod<void>('fitAllOverlays', <String, Object?>{
      'padding': padding,
    });
  }

  Future<void> zoomBy(double amount) {
    return _channel.invokeMethod<void>('zoomBy', <String, Object?>{
      'amount': amount,
    });
  }

  /// 截取当前地图视图的截图（原生高德 SDK 渲染内容，包括瓦片和所有覆盖物）。
  /// 返回 PNG 格式的字节数据，失败时返回 null。
  Future<Uint8List?> takeSnapshot() {
    return _channel.invokeMethod<Uint8List>('takeSnapshot');
  }
}
