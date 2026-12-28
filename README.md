# amap_native_plugin

在 Flutter 中嵌入原生高德地图，提供 Android、iOS、HarmonyOS 的基础地图渲染和交互。
本仓库不依赖 Pawrio App，示例与验证也不要求 App 可集成运行。
鸿蒙适配基线为 `adapt/amap-0.1.3-ohos-core`，基于现有 0.1.3 源码提交 `8d8560c`，保留原 Git 历史。

## 职责边界

提供地图展示、相机移动/缩放、点/线/圆覆盖物、点击与相机事件、自定义 marker 图片、原生地图 PNG 截图、可见性和生命周期，以及原生地点输入提示与逆地理编码。

宿主负责：SDK Key、用户隐私同意、运行时权限、页面路由、定位业务与数据上传、轨迹采集/回放调度、围栏告警、分享卡片和第三方分享。
地点搜索和逆地理编码由独立的 `AmapSearch` 模块调用各平台原生搜索 SDK，查询可以在创建地图视图前执行。
`shouldUseNativeMap` / `isMapRendererSupported` 的模拟器启发式也不作为插件能力；它不能证明设备实际渲染结果。

`AmapCircleGeofence` 保留已有类型名称，但只表示圆形绘制参数及 `contains` 几何计算，不注册系统围栏，不产生进出事件。
`showMyLocation` 控制地图 SDK 的蓝点图层，不提供独立的前台/后台定位服务。

## 源码结构

```text
lib/
  amap_native_plugin.dart                    # 公共入口及初始化
  amap_native_plugin_platform_interface.dart # 平台协议
  amap_native_plugin_method_channel.dart     # 初始化与搜索请求通道
  src/
    models/map_overlays.dart                 # 坐标、marker、polyline、circle
    map_controller.dart                      # 相机与截图控制
    map_view.dart                            # PlatformView、事件、可见性
    search.dart                             # 搜索 API、输入校验与结果模型
    marker_renderer.dart                     # Flutter marker 转 PNG
    ohos/amap_ohos.dart                       # 鸿蒙专属 Flutter 视图入口
android/.../amap_native_plugin/
  AmapNativePlugin.kt                        # 注册与初始化
  AmapSearchHandler.kt                       # Android 搜索请求与生命周期
  AmapMapViewFactory.kt                      # 创建与宿主生命周期
  AmapPlatformMapView.kt                     # 相机、事件、方法通道
  NativeMapView.kt                           # Surface / Texture 适配
  AmapOverlayController.kt                   # 覆盖物管理
  AmapPinRenderer.kt                         # 标记图像合成
  AmapSnapshotController.kt                  # 有限时、一次完成的截图请求
ios/.../amap_native_plugin/
  AmapNativePlugin.swift
  AmapSearchHandler.swift                    # iOS 搜索请求与生命周期
  AmapMapViewFactory.swift
  AmapPlatformMapView.swift
  AmapOverlayController.swift
  AmapPinRenderer.swift
  AmapSnapshotController.swift
ohos/
  src/main/ets/                             # 原生注册、视图、覆盖物与标记
    AmapSearchHandler.ets                    # 鸿蒙搜索请求与生命周期
```

鸿蒙 Dart 入口通过 `dartPluginClass` / `dartFileName` 自动注册，主入口不导入 `OhosView`，
使 Android/iOS 的 Dart 编译链不引用鸿蒙专属 Flutter 符号。这个入口需由社区鸿蒙 Flutter SDK 编译；
通用分析排除该专属文件，鸿蒙 HAP 构建单独校验它。

## 初始化与最小使用

宿主完成高德隐私说明和用户同意后，先初始化再创建地图。隐私参数默认 false，不由插件替宿主决定：

```dart
WidgetsFlutterBinding.ensureInitialized();
await AmapNative.init(
  androidApiKey: androidKey,
  iosApiKey: iosKey,
  ohosApiKey: harmonyKey,
  privacyShown: true,
  privacyAgreed: true,
);
```

三个平台使用各自申请的移动 SDK Key。鸿蒙 Key 对应宿主包名、签名及高德开放平台配置；不使用 Web Service Key。
旧 `androidPrivacyShown` / `androidPrivacyAgreed` 参数保留为弃用兼容参数，新接入使用通用参数。
0.1.4 移除搜索和设备策略 API，并将隐私状态默认值改为 false，包含不兼容变化。
当前公开包名为 amap_native_plugin，版本 1.0.0；省略 publish_to，发布时使用 PUB_HOSTED_URL=https://pub.dev。

```dart
AmapMapController? controller;

AmapMapView(
  initialCenter: const AmapLatLng(31.2304, 121.4737),
  initialZoom: 12,
  onMapCreated: (id) => controller = AmapMapController(id),
  pins: const [
    AmapMapPin(
      position: AmapLatLng(31.2304, 121.4737),
      label: 'Point A',
    ),
  ],
  polylines: const [
    AmapMapPolyline(
      points: [AmapLatLng(31.2304, 121.4737), AmapLatLng(31.2404, 121.4837)],
      dashed: true,
    ),
  ],
  circleGeofences: const [
    AmapCircleGeofence(center: AmapLatLng(31.2304, 121.4737), radiusMeters: 500),
  ],
  onMapTap: (position) { /* host interaction */ },
);

await controller?.moveCamera(center: const AmapLatLng(31.24, 121.48), zoom: 14);
await controller?.zoomBy(1);
await controller?.fitAllOverlays(padding: 48);
final png = await controller?.takeSnapshot();
```

地图必须得到有限且非零的布局尺寸。`initialCenter` / `initialZoom` 用于创建时状态，运行中相机移动使用 controller。
`pins`、`polylines`、`circleGeofences` 以新列表更新；`visible=false` 保留实例并停止交互，原生层与宿主前后台状态共同控制渲染。
`useTextureView` 是 Android 创建时参数，实例创建后需显式重建才能改变。
`zoomControlsEnabled` 控制 Android SDK 的缩放控件；iOS/HarmonyOS 用 `zoomBy` 自行组合 Flutter 控件。

### 地图渲染帧率

不调用帧率接口时，Android、iOS、HarmonyOS 均保留各自 SDK 原有默认帧率和调度逻辑，不在创建地图时注入 60 帧。
需要显式设置时，通过同一个 Dart 接口将 30 或 60 原值传给对应 SDK：

```dart
await controller?.setRenderFps(30);
await controller?.setRenderFps(60);
```

接口只接受整数 30 或 60，其他值在 Dart 侧抛出 `ArgumentError`；原生侧也校验参数。
设置作用于当前地图实例，不改变整个 Flutter 页面的帧率，不承诺设备实际始终达到该值。
只在设置发生变化时调用，不要在每个动画帧重复调用。

| 平台 | SDK 接口 | 语义 |
| --- | --- | --- |
| Android | `AMap.setRenderFps` | 显式目标帧率。当前锁定 SDK 设置后跳过原先的普通/动画/手势自适应目标选择；实际仍受负载限制。 |
| iOS | `MAMapView.maxRenderFrame` | 最大帧率。保留 SDK 默认 `isAllowDecreaseFrame = YES`，允许自动降帧。 |
| HarmonyOS | `AMap.setRenderFps` | SDK 渲染目标。地图异步就绪前的最新设置会保存并在创建时应用。 |

三端底层策略不同，这不是统一的「限制最高帧率且保留所有平台原生自适应」接口。

鸿蒙折线按输入列表下标复用原生覆盖物；点坐标与样式不变时不调用 SDK 更新。
缩短列表或使某条折线不足两个有效坐标时释放相应覆盖物；回放重播和分段增减也遵守这一规则。
折线与其 `movingPin` 的位置通过同一次方法通道调用下发，原生依次应用，不再拆成两次调用。
这减少更新间隙，但不代表 SDK 提供跨覆盖物的事务式渲染。
鸿蒙通道同时只发送一个折线更新，等待期间用最新进度替换待处理帧，原生返回后再发送；
中间帧不会排队延迟播放，销毁时丢弃待处理帧，标记定义变化时清除旧标记索引的位置更新。

自定义 marker 的 `child` 应有明确尺寸，会转换为 PNG。子组件异步图片重绘会触发补刷；同一时刻只有一个整组截图任务，
持续重绘不会并发堆积或使每个结果都过期。定义改变与已销毁视图的旧结果被丢弃。
图像转换错误通过 Flutter 错误通道报告，保留既有图像或原生默认 marker。
鸿蒙自定义图片的底部中心对应地图坐标；标签高于图片时锚点跟随图片实际底边，默认圆点仍使用中心锚点。
图片解码期间若移动位置变化，标记创建时使用最新位置。

截图只包含原生 SDK 地图与覆盖物，不包含 Flutter 按钮、`centerPin`、弹窗和分享卡片。
SDK 无图或超时返回 null；地图未就绪、隐藏、销毁或截图并发时通过平台错误报告。
鸿蒙截图要求地图实例存在、宿主处于前台且视图可见；以 SDK 截图回调的 `status == 1` 确认渲染完成，
并通过 `PixelMap.getImageInfo()` 校验图像尺寸为有限正数后编码 PNG，不依赖布局尺寸回调或可能漏发的地图加载事件。
瓦片、图片标记及最终视觉效果需用有效 Key 在真机验证，编译通过不代替地图验收。

## 地点搜索与地址解析

先调用 `AmapNative.init`，传入对应平台 Key 并确认用户隐私同意。搜索复用该 Key，
同时配置原生搜索 SDK 的隐私状态。Key 需要具备对应平台及搜索服务授权。

```dart
final places = await AmapSearch.searchPlaces(
  keyword: '人民公园',
  location: const AmapLatLng(30.67, 104.06),
  city: '成都',
  cityLimit: false,
);

final address = await AmapSearch.reverseGeocode(
  position: const AmapLatLng(30.67, 104.06),
  radiusMeters: 200,
);
```

- 所有坐标均为 GCJ-02。搜索不触发定位权限申请，偏置坐标由调用方提供。
- `searchPlaces` 为输入提示，关键词去除两端空白后为 1–80 个 UTF-16 单元。
  `city` 可选；启用 `cityLimit` 时必须提供城市。返回供应商顺序的建议，
  `AmapPlace.position` 可空，调用方按选点要求筛选并限制显示数量。
- `reverseGeocode` 返回 `AmapAddress?`，半径为 1–3000 米，默认 200 米。
  无地址返回 null；直辖市等可能返回空 city，字段保留 SDK 语义。
- 两个接口默认超时 15 秒，允许 1–60000 毫秒。各请求具有独立 ID 与原生对象，
  并发回调不会串用结果；超时和 Flutter engine 分离后释放待处理结果，
  忽略迟到回调。SDK 支持取消时同步取消底层请求，其余平台仅结束插件请求。
- 异常通过 `PlatformException` 返回，code 包括 `not_initialized`、
  `invalid_argument`、`auth_error`、`rate_limited`、`network_error`、
  `timeout`、`cancelled`、`sdk_error`；供应商错误码保存在
  `details['vendorCode']`。Dart 参数校验失败抛出 `ArgumentError`。
- 原生 SDK 搜索仍受高德服务授权、配额和网络限制，空列表与错误分别处理。
  UI 防抖、过期查询丢弃、候选列表及围栏业务由宿主负责。

## 平台依赖与宿主配置

### Android

当前沿用已固定的厂商合包：

```kotlin
implementation("com.amap.api:3dmap-location-search:11.1.200_loc11.1.200_sea9.7.4")
```

地图与搜索共用上述合包，搜索使用 `Inputtips` 和 `GeocodeSearch`。SDK 升级或拆分发行物需要独立验证。
consumer R8 规则随插件提供，保留实际需要的反射、JNI 和已知可选依赖规则，不迁入 App 的 Gradle/Kotlin 降级配置。
宿主需提供网络权限；使用蓝点时自行申请位置权限。初始化 Key 可以代替 Manifest 中的默认 Key 配置。

### iOS

CocoaPods 依赖 `AMap3DMap`、`AMapSearch ~> 9.8` 与 Flutter；搜索使用 `AMapSearchAPI`。
使用地图蓝点前，宿主配置 Info.plist 位置用途并取得权限。插件不会弹宿主隐私流程或启动后台定位。
帧率接口已使用本机实际 Flutter、MAMapKit、AMapFoundationKit、AMapSearchKit 和 iPhoneOS SDK 完成 Swift 类型检查；尚未做本轮 iOS App 链接构建和真机验收。

### HarmonyOS

使用社区 Flutter `ohos/3.44.9+ohos-1.0.0-beta`、DevEco Studio 和高德官方 OHPM SDK。
地图、common、location、search 依赖固定为 `11.2.1`；由 OHPM 解析，SDK HAR 与原生二进制不提交到仓库。
地图 SDK 依赖 location 组件，不等于插件提供独立定位 API。
每个 PlatformView 有独立名称、通道和覆盖物状态，SDK 全局回调按名称过滤，并在销毁时注销。

宿主 module.json5 至少声明：

```json
{"module":{"requestPermissions":[{"name":"ohos.permission.INTERNET"}]}}
```

使用蓝点时，另按宿主业务声明并在使用时申请 LOCATION / APPROXIMATELY_LOCATION。
插件不统一申请麦克风、相机、蓝牙、图库等与基础地图无关的权限。
原生 MapView 与宿主/视图生命周期同步；PNG 截图限制为一个在途请求，最长等待 5 秒，销毁时结束挂起请求。
无效或缺失鸿蒙 Key、未同意隐私、未就绪地图均返回明确错误。

## App 副本差异结论

对比来源为相邻 Pawrio App 的 `third_party/amap_native_plugin`，只迁移可独立复用的正确性修复：

| 差异 | 本轮处理 |
| --- | --- |
| 折线 dashed | 迁入 Dart 及各平台基础线覆盖物 |
| 异步 child marker 首帧后重绘 | 迁入，并补单任务执行与空尺寸保护 |
| reverseGeocode / AmapRegeocode | 由独立 AmapSearch 模块及统一 AmapAddress 模型承接 |
| isMapRendererSupported 改名 | 不迁入；移除模拟器启发式策略 |
| release debugNeedsPaint 防护、相机状态回写、TextureMapView、标签缩放及定位 | 主仓库已有，保留修复 |
| App 的单一生命周期状态 | 不覆盖主仓库已有的 hostActive / requestedVisible 双状态管理 |
| App 工具链版本、宠物状态颜色语义、设备/接口与业务流程 | 不迁入 |

## 验证与发布

验证范围为插件和隔离探针，正式 App 集成与有效 Key 真机验收分别进行。
搜索模块验证参数边界、无坐标建议、空结果、并发隔离、超时取消及 SDK 原始错误码。

```sh
# 使用已安装的 Flutter SDK，在插件根目录运行
flutter pub get --no-example
flutter test --no-pub
dart analyze lib test
# 独立 example 沿用原有 Android/iOS 宿主
cd example
flutter run --dart-define=AMAP_ANDROID_API_KEY=... --dart-define=AMAP_IOS_API_KEY=...
```

轨迹更新专项：

```sh
flutter test --no-pub test/track_replay_updates_test.dart test/marker_repaint_test.dart
flutter test --no-pub test/render_fps_test.dart
# 使用已有 Node.js（支持 node:test）和已有 TypeScript，不要求全局安装。
TYPESCRIPT_PATH=/path/to/typescript/lib/typescript.js node --test test/ohos_overlay_renderer_test.cjs
```

`track_replay_updates_test.dart` 在标准 SDK 验证 Android 原有分开发送行为，在鸿蒙 SDK 额外验证
折线与移动标记合并发送；原生逻辑测试覆盖连续 120 帧复用、静态线无重复更新、样式变化、空分段、
删除与销毁、图片锚点和异步解码。原生测试替换 SDK 边界，实际 ArkTS 类型和 SDK 兼容性仍由 HAP 构建验证。
鸿蒙 Dart 专项还验证通道繁忙时只发送最新帧，以及等待期间移除标记和销毁视图的边界。
帧率专项验证 Dart 通道隔离、非法参数和原生错误传递，以及鸿蒙未设置时不调用 SDK 帧率接口、显式 30/60 切换、异步创建前设置和销毁边界。

鸿蒙采用隔离的最小宿主进行 HAP 编译，校验 Dart 自动注册、原生 PlatformView 和高德动态库打包。
该探针使用本机调试签名、仅用于构建；若包名复用现有应用，不应直接覆盖安装。

搜索接入阶段的 24 项测试与 Dart 静态分析通过。新增搜索代码已通过隔离 Android Debug AAR、鸿蒙签名 Debug HAP 构建，以及 Swift 语法和 podspec Ruby 语法检查。
历史搜索接入阶段没有完成 iOS 链接验证。本轮帧率修改完成实际 SDK 的 Swift 类型检查；类型检查不等于 App 链接构建或真机验收，`pod lib lint` 尚未执行。
鸿蒙隔离 App 已在真机验证地图瓦片、头像 marker、拖动与双击缩放、500 米虚线圆围栏、Tab 切换与前后台恢复。
0.1.5 已修复 0.1.4 的截图失败，轨迹页分享预览完整显示地图 PNG 和统计卡片。
轨迹修复专项通过标准 SDK 地图测试 18 项、鸿蒙通道测试 5 项，以及两套 SDK 的静态分析；原生逻辑专项在新增帧率默认值与切换覆盖后为 9 项。
轨迹修复阶段的鸿蒙 Release HAP 已在保留 App 数据的真机覆盖安装；暂停和地图平移截图确认图片针尖对齐、覆盖层叠放正常。
新增公开帧率接口的 Release HAP 已构建通过；本轮覆盖安装/启动未确认成功，检查时设备已断开，正式接口的真机验收待复测。
原生回放更新开销与通道积压由专项回归验证；系统合成表面 FPS 不等于地图覆盖物帧率，尚不据此认定卡顿完全解决。
分享发送和保存相册尚未验证。
搜索模块的 App 接入与有效 Key 真机查询待插件发布后进行。
搜索的 Android/iOS 真机验收仍待完成，鸿蒙本轮完成构建验证。
发布版本为 1.0.0，pubspec、CocoaPods 与 OHPM 元数据版本保持一致。
公开发布使用 `PUB_HOSTED_URL=https://pub.dev dart pub publish --dry-run`，审核归档后执行同来源的 `dart pub publish`。
`.pubignore` 排除本地发布脚本、FVM、IDE、SDK HAR 和构建缓存。

## 官方参考

- [高德 HarmonyOS 地图创建指南](https://developer.amap.com/api/harmonyosnext-map3d-sdk/guide/create-map/show-map)
- [高德 HarmonyOS 地图 SDK API](https://a.amap.com/lbs-dev-yuntu/static/reference/harmonyosnext-sdk/map/docs/mapDocs/classes/AMap.AMap.html)
- [Android 纯地图发行物元数据](https://repo.maven.apache.org/maven2/com/amap/api/3dmap/maven-metadata.xml)
