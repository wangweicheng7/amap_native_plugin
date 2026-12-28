const assert = require('node:assert/strict');
const { test } = require('node:test');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require(process.env.TYPESCRIPT_PATH || 'typescript');

// Execute the production ArkTS logic with SDK boundaries replaced; the HAP
// build separately checks ArkTS types and the real SDK method signatures.
function harness() {
  const lines = [];
  const markers = [];
  const frameRates = [];
  let decode = async () => ({ release: async () => {} });
  class LatLng {
    constructor(latitude, longitude) { Object.assign(this, { latitude, longitude }); }
  }
  class ArrayList extends Array { add(value) { this.push(value); } }
  class Options {
    addAll(points) { this.points = points; return this; }
  }
  for (const name of ['Color', 'Width', 'DottedLine', 'ZIndex', 'Position', 'Title', 'Snippet', 'Draggable', 'Icon']) {
    Options.prototype[`set${name}`] = function(value) { this[name] = value; return this; };
  }
  Options.prototype.setAnchor = function(u, v) { this.anchor = [u, v]; return this; };
  const sdk = {
    LatLng, PolylineOptions: Options, MarkerOptions: Options,
    BitmapDescriptorFactory: { fromPixelMapSync: bitmap => ({ bitmap }) },
    MapViewManager: { getInstance: () => ({ registerMapViewCreatedCallback() {}, unregisterMapViewCreatedCallback() {} }) },
    OnCameraChangeListener: class {},
  };
  const map = {
    setRenderFps(fps) { frameRates.push(fps); },
    getUiSettings() { return { setZoomControlsEnabled() {} }; },
    setOnCameraChangeListener() {}, setOnMapClickListener() {}, setMyLocationEnabled() {},
    addPolyline(options) {
      const line = { options, updates: [], removed: 0, remove() { this.removed++; } };
      for (const method of ['setPoints', 'setColor', 'setWidth', 'setDottedLine']) {
        line[method] = value => line.updates.push([method, value]);
      }
      lines.push(line);
      return line;
    },
    addMarker(options) {
      const marker = { options, position: options.Position, removed: 0,
        setPosition(position) { this.position = position; }, remove() { this.removed++; } };
      markers.push(marker);
      return marker;
    },
  };
  class Canvas {
    constructor(width, height) { Object.assign(this, { width, height }); }
    getContext() { return this; }
    measureText(text) { return { width: text.length * 8 }; }
    clearRect() {} drawImage() {} beginPath() {} arc() {} fill() {} fillRect() {} fillText() {}
    getPixelMap() { return { release() {} }; }
  }
  const cache = new Map();
  function load(name) {
    if (cache.has(name)) return cache.get(name);
    let source = fs.readFileSync(path.join(__dirname, '../ohos/src/main/ets', `${name}.ets`), 'utf8');
    if (name === 'AmapPlatformView') {
      // ArkUI's declarative component is compiled only by the actual HAP build.
      source = source.slice(0, source.indexOf('@Component')) + source.slice(source.indexOf('export class AmapPlatformView'));
    }
    const output = ts.transpileModule(source, {
      compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 },
    }).outputText;
    const module = { exports: {} };
    const imports = specifier => {
      if (specifier === '@amap/amap_lbs_map3d') return sdk;
      if (specifier === '@ohos.util.ArrayList') return { default: ArrayList };
      if (specifier === '@kit.ImageKit') return { image: {
        createImageSource: () => ({ createPixelMap: () => decode(), release: async () => {} }),
      } };
      if (specifier.endsWith('/PlatformView')) return { default: class {} };
      if (specifier.endsWith('/MethodChannel')) return { default: class { setMethodCallHandler() {} } };
      if (specifier.startsWith('./')) return load(specifier.slice(2));
      throw new Error(`Unexpected native import: ${specifier}`);
    };
    vm.runInNewContext(output, {
      exports: module.exports, require: imports, Map, Uint8Array, Number,
      OffscreenCanvas: Canvas, vp2px: value => value * 3, setTimeout, clearTimeout,
    }, { filename: `${name}.ets` });
    cache.set(name, module.exports);
    return module.exports;
  }
  const { OverlayRenderer } = load('OverlayRenderer');
  return {
    renderer: new OverlayRenderer(map), lines, markers, frameRates, load,
    setDecode: value => { decode = value; },
    createMap: view => view.created({
      onCreate() {}, onResume() {}, onPause() {}, onDestroy() {},
      getMapAsync(callback) { callback(map); },
    }, view.mapViewName),
  };
}

const point = (latitude, longitude) => new Map(Object.entries({ latitude, longitude }));
const line = (points, options = {}) => new Map(Object.entries({ points, ...options }));

test('replay reuses both overlays and only changes the growing line', () => {
  const h = harness();
  const full = line([point(30, 104), point(31, 105)], { dashed: true });
  h.renderer.updateLines([full, line([point(30, 104), point(30.1, 104.1)])]);
  for (let frame = 2; frame <= 120; frame++) {
    h.renderer.updateLines([full, line([point(30, 104), point(30 + frame / 200, 104)])]);
  }
  assert.equal(h.lines.length, 2);
  assert.equal(h.lines[0].updates.length, 0);
  assert.equal(h.lines[1].updates.length, 119);
  assert.ok(h.lines[1].updates.every(([name]) => name === 'setPoints'));
  assert.ok(h.lines.every(value => value.removed === 0));
});

test('equal coordinates skip SDK work and style changes preserve the overlay', () => {
  const h = harness();
  h.renderer.updateLines([line([point(30, 104), point(31, 105)])]);
  h.renderer.updateLines([line([point(30, 104), point(31, 105)])]);
  assert.equal(h.lines[0].updates.length, 0);
  h.renderer.updateLines([line([point(30, 104), point(31, 105)], { color: 123, width: 8, dashed: true })]);
  assert.equal(h.lines.length, 1);
  assert.deepEqual(h.lines[0].updates, [['setColor', 123], ['setWidth', 24], ['setDottedLine', true]]);
});

test('empty segments keep their list index and removing lines releases only stale overlays', () => {
  const h = harness();
  const points = [point(30, 104), point(31, 105)];
  h.renderer.updateLines([line([]), line(points)]);
  h.renderer.updateLines([line(points), line(points)]);
  assert.equal(h.lines.length, 2);
  h.renderer.updateLines([line([]), line(points)]);
  assert.equal(h.lines[0].removed, 0);
  assert.equal(h.lines[1].removed, 1);
  h.renderer.updateLines([]);
  assert.equal(h.lines[0].removed, 1);
  h.renderer.dispose();
  assert.ok(h.lines.every(value => value.removed === 1));
});

test('custom image pins use the image bottom and fallback circles stay centered', async () => {
  const h = harness();
  const { renderMarker } = h.load('MarkerRenderer');
  const image = await renderMarker(new Map(Object.entries({ imageBytes: new Uint8Array([1]), imageWidth: 44, imageHeight: 48 })));
  assert.equal(image.anchorU, 0.5);
  assert.equal(image.anchorV, 1);
  const circle = await renderMarker(new Map());
  assert.equal(circle.anchorV, 0.5);
  const labeled = await renderMarker(new Map(Object.entries({ imageBytes: new Uint8Array([1]), imageWidth: 44, imageHeight: 20, label: 'Tall label', labelTextScaleFactor: 2 })));
  assert.equal(labeled.anchorV, (52 + 20) / (2 * 52));
  assert.ok(labeled.anchorU < 0.5);
});

test('bitmap decoding uses the latest playback position and the calculated anchor', async () => {
  const h = harness();
  let finish;
  h.setDecode(() => new Promise(resolve => { finish = resolve; }));
  const pin = new Map(Object.entries({ position: point(30, 104), imageBytes: new Uint8Array([1]), imageWidth: 44, imageHeight: 48 }));
  const pending = h.renderer.updatePins([pin]);
  pin.set('position', point(31, 105));
  finish({ release: async () => {} });
  await pending;
  assert.equal(h.markers[0].position.latitude, 31);
  assert.deepEqual(Array.from(h.markers[0].options.anchor), [0.5, 1]);
  h.renderer.movePins([new Map(Object.entries({ index: 0, position: point(32, 106) }))]);
  assert.equal(h.markers.length, 1);
  assert.equal(h.markers[0].position.latitude, 32);
  h.renderer.dispose();
  assert.equal(h.markers[0].removed, 1);
});

test('disposed renderer discards an in-flight marker decode', async () => {
  const h = harness();
  let finish;
  h.setDecode(() => new Promise(resolve => { finish = resolve; }));
  const pending = h.renderer.updatePins([new Map(Object.entries({ position: point(30, 104), imageBytes: new Uint8Array([1]) }))]);
  h.renderer.dispose();
  finish({ release: async () => {} });
  await pending;
  assert.equal(h.markers.length, 0);
});

test('one native channel call updates lines and marker positions; legacy calls still work', async () => {
  const h = harness();
  const { AmapPlatformView } = h.load('AmapPlatformView');
  const pins = [new Map([['position', point(30, 104)]])];
  const view = new AmapPlatformView(1, new Map([['pins', pins]]), {}, true, () => {});
  const events = [];
  view.overlays = { updateLines: values => events.push(['lines', values]), movePins: values => events.push(['pins', values]) };
  const updates = [new Map(Object.entries({ index: 0, position: point(31, 105) }))];
  const result = { success() { events.push(['success']); }, error(...args) { assert.fail(String(args)); } };
  view.onMethodCall({ method: 'updatePolylines', args: new Map([['polylines', []], ['movingPinUpdates', updates]]) }, result);
  await Promise.resolve();
  assert.deepEqual(events.map(([name]) => name), ['lines', 'pins', 'success']);
  assert.equal(pins[0].get('position').get('latitude'), 31);
  events.length = 0;
  view.onMethodCall({ method: 'updateMovingPins', args: new Map([['updates', updates]]) }, result);
  await Promise.resolve();
  assert.deepEqual(events.map(([name]) => name), ['pins', 'success']);
});

test('maps preserve SDK defaults until a frame rate is explicitly requested', async () => {
  const h = harness();
  const { AmapPlatformView } = h.load('AmapPlatformView');
  const view = new AmapPlatformView(1, new Map(), {}, true, () => {});
  h.createMap(view);
  assert.deepEqual(h.frameRates, []);
  async function set(fps) {
    let error;
    let succeeded = false;
    view.onMethodCall({ method: 'setRenderFps', args: new Map([['fps', fps]]) }, {
      success() { succeeded = true; }, error(code) { error = code; },
    });
    await Promise.resolve();
    return { error, succeeded };
  }
  assert.equal((await set(30)).succeeded, true);
  assert.equal((await set(60)).succeeded, true);
  assert.deepEqual(h.frameRates, [30, 60]);
  for (const invalid of [0, 15, 45, 30.5, 120, '30', NaN, null]) {
    assert.deepEqual(await set(invalid), { error: 'invalid_arguments', succeeded: false });
  }
  assert.deepEqual(h.frameRates, [30, 60]);
  view.dispose();
  assert.deepEqual(await set(30), { error: 'map_disposed', succeeded: false });
  assert.deepEqual(h.frameRates, [30, 60]);
});

test('a requested frame rate survives asynchronous SDK map creation', async () => {
  const h = harness();
  const { AmapPlatformView } = h.load('AmapPlatformView');
  const view = new AmapPlatformView(1, new Map(), {}, true, () => {});
  view.onMethodCall({ method: 'setRenderFps', args: new Map([['fps', 30]]) }, {
    success() {}, error(code) { assert.fail(code); },
  });
  await Promise.resolve();
  assert.deepEqual(h.frameRates, []);
  h.createMap(view);
  assert.deepEqual(h.frameRates, [30]);
});
