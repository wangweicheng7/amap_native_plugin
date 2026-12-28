import ArrayList from '@ohos.util.ArrayList';
import { AMap, Circle, CircleOptions, DottedLineType, LatLng, Marker, MarkerOptions, Polyline, PolylineOptions } from '@amap/amap_lbs_map3d';
import { Arguments, booleanOf, coordinateOf, mapsOf, numberOf, textOf } from './Protocol';
import { MarkerImage, renderMarker } from './MarkerRenderer';

class RenderedLine {
  readonly overlay: Polyline;
  points: ArrayList<LatLng>;
  color: number;
  width: number;
  dashed: boolean;

  constructor(overlay: Polyline, points: ArrayList<LatLng>, color: number, width: number, dashed: boolean) {
    this.overlay = overlay;
    this.points = points;
    this.color = color;
    this.width = width;
    this.dashed = dashed;
  }
}

function samePoints(left: ArrayList<LatLng>, right: ArrayList<LatLng>): boolean {
  if (left.length !== right.length) return false;
  for (let index = 0; index < left.length; index++) {
    if (left[index].latitude !== right[index].latitude || left[index].longitude !== right[index].longitude) return false;
  }
  return true;
}

export class OverlayRenderer {
  private circles: Circle[] = [];
  private lines: Map<number, RenderedLine> = new Map();
  private markers: Map<number, Marker> = new Map();
  private images: MarkerImage[] = [];
  private generation: number = 0;

  private readonly map: AMap;
  constructor(map: AMap) { this.map = map; }

  updateCircles(values: Arguments[]): void {
    this.circles.forEach((circle: Circle) => circle.remove());
    this.circles = [];
    values.forEach((value: Arguments) => {
      const center = coordinateOf(value.get('center'));
      const radius = numberOf(value.get('radiusMeters'), 0);
      if (center === undefined || radius <= 0) return;
      const options = new CircleOptions().setCenter(center).setRadius(radius)
        .setStrokeWidth(vp2px(numberOf(value.get('strokeWidth'), 2)))
        .setStrokeColor(numberOf(value.get('strokeColor'), 0xFF2563EB))
        .setFillColor(numberOf(value.get('fillColor'), 0x332563EB))
        .setDottedLineType(DottedLineType.DOTTEDLINE_TYPE_SQUARE).setUsePolylineStroke(true);
      const circle = this.map.addCircle(options);
      if (circle !== undefined) this.circles.push(circle);
    });
  }

  updateLines(values: Arguments[]): void {
    values.forEach((value: Arguments, index: number) => {
      const points = new ArrayList<LatLng>();
      mapsOf(value.get('points')).forEach((point: Arguments) => {
        const coordinate = coordinateOf(point);
        if (coordinate !== undefined) points.add(coordinate);
      });
      if (points.length < 2) {
        this.lines.get(index)?.overlay.remove();
        this.lines.delete(index);
        return;
      }
      const color = numberOf(value.get('color'), 0xFFFF5B00);
      const width = vp2px(numberOf(value.get('width'), 6));
      const dashed = booleanOf(value.get('dashed'));
      const existing = this.lines.get(index);
      if (existing !== undefined) {
        if (!samePoints(existing.points, points)) {
          existing.overlay.setPoints(points);
          existing.points = points;
        }
        if (existing.color !== color) existing.overlay.setColor(color);
        if (existing.width !== width) existing.overlay.setWidth(width);
        if (existing.dashed !== dashed) existing.overlay.setDottedLine(dashed);
        existing.color = color;
        existing.width = width;
        existing.dashed = dashed;
        return;
      }
      const options = new PolylineOptions().addAll(points)
        .setColor(color).setWidth(width).setDottedLine(dashed);
      const line = this.map.addPolyline(options);
      if (line !== undefined) this.lines.set(index, new RenderedLine(line, points, color, width, dashed));
    });
    this.lines.forEach((line: RenderedLine, index: number) => {
      if (index >= values.length) {
        line.overlay.remove();
        this.lines.delete(index);
      }
    });
  }

  async updatePins(values: Arguments[]): Promise<void> {
    const generation = ++this.generation;
    this.clearMarkers();
    for (let index = 0; index < values.length; index++) {
      const value = values[index];
      if (coordinateOf(value.get('position')) === undefined) continue;
      const icon = await renderMarker(value);
      if (generation !== this.generation) { icon.release(); return; }
      // Playback may advance while the bitmap is decoding.
      const position = coordinateOf(value.get('position'));
      if (position === undefined) { icon.release(); continue; }
      const marker = this.map.addMarker(new MarkerOptions().setPosition(position)
        .setTitle(textOf(value.get('title'))).setSnippet(textOf(value.get('snippet')))
        .setDraggable(booleanOf(value.get('draggable'))).setAnchor(icon.anchorU, icon.anchorV).setIcon(icon.descriptor));
      if (marker !== undefined) { this.markers.set(index, marker); this.images.push(icon); }
      else icon.release();
    }
  }

  movePins(updates: Arguments[]): void {
    updates.forEach((update: Arguments) => {
      const index = numberOf(update.get('index'), -1);
      const coordinate = coordinateOf(update.get('position'));
      if (coordinate !== undefined) this.markers.get(index)?.setPosition(coordinate);
    });
  }

  dispose(): void {
    ++this.generation;
    this.clearMarkers();
    this.circles.forEach((circle: Circle) => circle.remove());
    this.lines.forEach((line: RenderedLine) => line.overlay.remove());
    this.circles = [];
    this.lines.clear();
  }

  private clearMarkers(): void {
    this.markers.forEach((marker: Marker) => marker.remove());
    this.images.forEach((image: MarkerImage) => image.release());
    this.markers.clear();
    this.images = [];
  }
}
