## 1.0.2

- Android、iOS 和鸿蒙支持 `AmapMapView.initialViewMode` 和 `AmapMapController.setViewMode`。切换 2D/3D 时保留中心、缩放和朝向，重新定位时保留当前模式。
- 新增 `AmapMapController.resetBearing`，将地图转回正北并保留中心、缩放和倾角，调用方可通过 `animated` 开启原生相机动画。

## 1.0.1

- 新增三端 `AmapMapController.setRenderFps(30/60)`，仅在显式调用时传递设置，未设置保留各 SDK 默认策略；保留 iOS SDK 默认自动降帧，文档区分 Android 显式目标与 iOS 最大帧率语义。
- 帧率设置校验参数，鸿蒙支持地图异步创建前保存设置，补充通道及原生生命周期回归；版本号不变。
- 鸿蒙图片标记以图片底部对齐地图坐标，保留默认圆点的中心锚点；标签高于图片时按合成画布计算锚点。
- 鸿蒙折线按列表位置复用，只更新变化的坐标与样式，不再在回放每帧删除重建整组覆盖物。
- 鸿蒙回放在同一次方法通道调用中更新折线与移动标记；图片解码完成后使用最新播放位置。
- 鸿蒙回放只保留一个在途更新和最新待处理帧，原生繁忙时不积压旧进度；销毁后丢弃待处理更新。
- 补充折线复用、标记锚点、异步解码生命周期及回放通道回归测试；版本号保持 1.0.0。

## 1.0.0

- 新增 AmapSearch.searchPlaces 与 reverseGeocode，统一 Android、iOS、鸿蒙的原生搜索 SDK。
- 地点建议保留可空坐标，地址解析保留空字段与无结果语义。
- 搜索请求支持独立回调、超时与分离清理，统一异常分类并保留 SDK 错误码。
- iOS 新增 AMapSearch ~> 9.8，鸿蒙新增 @amap/amap_lbs_search 11.2.1。

## 0.1.5

* Fix HarmonyOS snapshots blocked by unavailable layout dimensions or a potentially missed map-loaded event.
* Require a visible foreground map, SDK rendering-complete status, and finite positive PixelMap dimensions before encoding snapshot PNGs.

## 0.1.4

* Split Dart and native code into map view, overlays, marker rendering and lifecycle responsibilities.
* Add HarmonyOS native AMap SDK support with an isolated Dart platform entry.
* Add dashed polylines and refresh asynchronous Flutter marker images without recreating maps.
* **Breaking:** remove place search and device/emulator fallback APIs from the core map plugin.
* **Breaking:** privacy state now defaults to false; retain deprecated Android parameter aliases.
* Add bounded, single-completion snapshot controllers with lifecycle cancellation.

## 0.1.3

- Add TextureMapView support with lifecycle-safe pause, resume, and disposal.
- Add native map visibility updates, zoom controls, and PNG snapshots.
- Add release-safe marker rendering and consumer R8 rules for the AMap SDK.
- Add emulator-aware native map availability checks.

## 0.1.2

- Add native input-tip place search on Android and iOS through `AmapNative.searchPlaces`.

## 0.1.1

- Add optional polyline moving pins that follow dynamically updated route endpoints.
- Add circle containment checks and a three-geofence random-pin example.
- Add map camera control helpers and Flutter widget marker rendering for native pins.

## 0.1.0

- Add native map pins and map tap callbacks on Android and iOS.
- Add native polyline drawing with customizable color and width.
- Add runtime updates for pins, polylines, and circle geofences.
- Add optional polyline moving pins that follow dynamically updated route endpoints.
- Add circle containment checks and a three-geofence random-pin example.
- Add dashed circle geofence strokes and expand the example app.

## 0.0.1

- Initial release.
- Add Android and iOS native AMap platform views.
- Add SDK initialization for Android and iOS API keys.
- Add circle geofence drawing with customizable radius, stroke, and fill.
- Add dynamic geofence updates, map camera callbacks, and customizable center pins.
