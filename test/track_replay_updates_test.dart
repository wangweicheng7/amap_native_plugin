import 'dart:async';

import 'package:amap_native_plugin/amap_native_plugin.dart';
import 'package:amap_native_plugin/amap_native_plugin_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _HarmonyMapPlatform extends AmapNativePluginPlatform {
  @override
  Widget buildMapView({
    required Map<String, Object?> creationParams,
    required PlatformViewCreatedCallback onPlatformViewCreated,
    Set<Factory<OneSequenceGestureRecognizer>>? gestureRecognizers,
  }) => _MapSurface(onCreated: onPlatformViewCreated);
}

class _MapSurface extends StatefulWidget {
  const _MapSurface({required this.onCreated});
  final PlatformViewCreatedCallback onCreated;

  @override
  State<_MapSurface> createState() => _MapSurfaceState();
}

class _MapSurfaceState extends State<_MapSurface> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onCreated(99));
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  final originalPlatform = AmapNativePluginPlatform.instance;
  final calls = <MethodCall>[];
  final channels = <MethodChannel>[];
  var created = 0;
  Future<void> Function(MethodCall)? delayCall;
  const pin = AmapMapPin(position: AmapLatLng(30, 104));

  Widget map(double latitude, {bool includePin = true}) => MaterialApp(
    home: SizedBox(
      width: 300,
      height: 300,
      child: AmapMapView(
        polylines: [
          AmapMapPolyline(
            points: [const AmapLatLng(30, 104), AmapLatLng(latitude, 105)],
            movingPin: includePin ? pin : null,
          ),
        ],
      ),
    ),
  );

  void recordChannel(int id) {
    final channel = MethodChannel('amap_native_plugin/map_view_$id');
    channels.add(channel);
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      await delayCall?.call(call);
      return null;
    });
  }

  setUp(() {
    calls.clear();
    created = 0;
    delayCall = null;
    AmapNativePluginPlatform.instance = _HarmonyMapPlatform();
    recordChannel(99);
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      call,
    ) async {
      if (call.method == 'create') {
        created++;
        recordChannel((call.arguments as Map)['id'] as int);
        return 42;
      }
      return null;
    });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    AmapNativePluginPlatform.instance = originalPlatform;
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
    for (final channel in channels) {
      messenger.setMockMethodCallHandler(channel, null);
    }
    channels.clear();
  });

  for (final platform in TargetPlatform.values.where(
    (value) => value.name == 'android' || value.name == 'ohos',
  )) {
    testWidgets('${platform.name} forwards replay endpoints without new pins', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      await tester.pumpWidget(map(31));
      await tester.pumpAndSettle();
      calls.clear();
      await tester.pumpWidget(map(32));
      await tester.pumpAndSettle();

      final combined = platform.name == 'ohos';
      expect(calls.map((call) => call.method), [
        'updatePolylines',
        if (!combined) 'updateMovingPins',
      ]);
      final updates = combined
          ? (calls.single.arguments as Map)['movingPinUpdates']
          : (calls.last.arguments as Map)['updates'];
      expect(updates, [
        {
          'index': 0,
          'position': {'latitude': 32.0, 'longitude': 105.0},
        },
      ]);
      expect(created, platform.name == 'android' ? 1 : 0);

      calls.clear();
      await tester.pumpWidget(map(32, includePin: false));
      await tester.pumpAndSettle();
      expect(calls.any((call) => call.method == 'updateMovingPins'), isFalse);
      if (combined) {
        expect(
          (calls
                  .firstWhere((call) => call.method == 'updatePolylines')
                  .arguments
              as Map)['movingPinUpdates'],
          isEmpty,
        );
      }
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
      expect(tester.takeException(), isNull);
    });

    if (platform.name == 'ohos') {
      for (final end in ['latest', 'remove-pin', 'dispose']) {
        testWidgets('ohos coalesces busy replay updates through $end', (
          tester,
        ) async {
          debugDefaultTargetPlatformOverride = platform;
          await tester.pumpWidget(map(31));
          await tester.pumpAndSettle();
          calls.clear();
          final gate = Completer<void>();
          var block = true;
          delayCall = (call) async {
            if (call.method == 'updatePolylines' && block) {
              block = false;
              await gate.future;
            }
          };
          await tester.pumpWidget(map(32));
          await tester.pumpWidget(map(33));
          await tester.pumpWidget(map(34));
          expect(
            calls.where((call) => call.method == 'updatePolylines'),
            hasLength(1),
          );
          if (end == 'dispose') {
            await tester.pumpWidget(const SizedBox());
          } else if (end == 'remove-pin') {
            await tester.pumpWidget(map(34, includePin: false));
          }
          gate.complete();
          await tester.pumpAndSettle();
          final updates = calls
              .where((call) => call.method == 'updatePolylines')
              .toList();
          expect(updates, hasLength(end == 'dispose' ? 1 : 2));
          if (end != 'dispose') {
            final latest = updates.last.arguments as Map;
            final lines = latest['polylines'] as List;
            expect(((lines.single as Map)['points'] as List).last, {
              'latitude': 34.0,
              'longitude': 105.0,
            });
            expect(
              latest['movingPinUpdates'],
              end == 'remove-pin' ? isEmpty : isNotEmpty,
            );
          }
          await tester.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
