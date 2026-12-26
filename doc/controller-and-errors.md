# Controller, helpers and errors

## Controller

`MKMapViewController` is `MKMapView`'s imperative surface. You get it from
`onMapCreated`, and every member returns a `Future`:

```dart @example /test/doc/controller_and_errors.dart#tour
Future<void> tour(
  MKMapViewController controller,
  Coordinate coordinate,
  Offset offset,
) async {
  if (await controller.camera case final camera?) {
    await controller.setCamera(camera.copyWith(distance: camera.distance / 2));
  }
  if (await controller.region case final region?) {
    await controller.setRegion(region, animated: false);
  }
  await controller.setCenter(coordinate);
  final point = await controller.convertToPoint(coordinate);
  final tapped = await controller.convertToCoordinate(offset);
  const id = MKAnnotationId('apple-park');
  final selected = await controller.selectAnnotation(id);
  await controller.deselectAnnotation(id);
  final isSelected = await controller.isAnnotationSelected(id);
  final opened = await controller.openLookAround(coordinate);
  final png = await controller.takeSnapshot(
    const MKMapSnapshotOptions(showsPointsOfInterest: false),
  );
}
```

| Member | MapKit |
| --- | --- |
| `camera` | `MKMapView.camera` |
| `region` | `MKMapView.region` |
| `setCamera(camera, animated:)` | `setCamera(_:animated:)` |
| `setRegion(region, edgePadding:, animated:)` | `setRegion(_:animated:)`, `setVisibleMapRect(_:edgePadding:animated:)` |
| `setCenter(coordinate, animated:)` | `setCenter(_:animated:)` |
| `convertToPoint(coordinate)` | `convert(_:toPointTo:)` |
| `convertToCoordinate(offset)` | `convert(_:toCoordinateFrom:)` |
| `selectAnnotation(id)` | `selectAnnotation(_:animated:)` |
| `deselectAnnotation(id)` | `deselectAnnotation(_:animated:)` |
| `isAnnotationSelected(id)` | `selectedAnnotations` |
| `openLookAround(coordinate)` | `MKLookAroundViewController` |
| `takeSnapshot([options])` | `MKMapSnapshotter` |
| `addTileOverlay(overlay)` | `addOverlay(_:level:)` |
| `removeTileOverlay(id)` | `removeOverlay(_:)` |
| `dispose()` | — |

`animated` defaults to `true`. `camera`, `region` and the conversions return
`null` before the view's first layout — there is no meaningful camera for a
zero-sized view yet. `selectAnnotation` / `deselectAnnotation` return `false`
when the id isn't on the map (e.g. racing a rebuild that removed it) and
`selectAnnotation` also for a hidden annotation, so you can tell whether
anything happened. `openLookAround` returns `false` when no Look Around scene
exists for the coordinate, and `removeTileOverlay` when the id isn't on the map.
`takeSnapshot` returns PNG bytes; its `options` mirror
`MKMapSnapshotter.Options`.

Calls run on an internal serial queue — concurrent calls execute in source
order. `takeSnapshot` and `openLookAround` hold that queue until they finish:
later calls wait, and so do the updates of the `MKMapView` widget.
`controller.dispose()` runs automatically when the owning `MKMapView` widget
unmounts.

### Moving the camera

`setRegion`, `setCenter`, `region` and `fitCoordinates` work in the part of the
map inside `layoutMargins`. For a single move, `edgePadding` keeps more points
free, for example above a sheet:

```dart @example /test/doc/controller_and_errors.dart#sheet
Future<void> showAboveSheet(
  MKMapViewController controller,
  Iterable<Coordinate> stops, {
  required double sheetHeight,
}) => controller.fitCoordinates(
  stops,
  edgePadding: EdgeInsets.fromLTRB(24, 24, 24, sheetHeight + 24),
);
```

The Future of a move completes when the move starts. `MKMapView.onCameraIdle`
says that it ended. MapKit doesn't say who moved the camera, so a move by the
user and one by your code look alike.

MapKit also picks the duration. To pick it yourself, set the camera on every
frame:

```dart @example /test/doc/controller_and_errors.dart#fly
/// Moves to [to] in [animation]'s duration; stop the animation to end early.
Future<void> fly(
  MKMapViewController controller,
  AnimationController animation, {
  required MKMapCamera to,
}) async {
  final from = await controller.camera;
  if (from == null) return; // not laid out yet
  final start = from.centerCoordinate;
  final end = to.centerCoordinate;
  double lerp(double a, double b, double t) => a + (b - a) * t;
  // The short way round, for longitude and heading.
  double turn(double a, double b, double t) =>
      a + ((b - a) - 360 * ((b - a) / 360).roundToDouble()) * t;

  void step() {
    final t = Curves.easeInOut.transform(animation.value);
    controller.setCamera(
      MKMapCamera(
        centerCoordinate: Coordinate(
          latitude: lerp(start.latitude, end.latitude, t),
          longitude: turn(start.longitude, end.longitude, t),
        ),
        // Geometric, so that it zooms at an even speed.
        distance: from.distance * pow(to.distance / from.distance, t),
        heading: turn(from.heading, to.heading, t),
        pitch: lerp(from.pitch, to.pitch, t),
      ),
      animated: false,
    );
  }

  animation.addListener(step);
  try {
    await animation.forward(from: 0).orCancel;
  } on TickerCanceled {
    // Stopped or disposed before the end.
  } finally {
    animation.removeListener(step);
  }
}
```

Stop the animation when the user touches the map, or the two pull at the camera
together.

### Projecting without a round trip

`convertToPoint` asks MapKit and answers a frame later. To draw Flutter widgets
that stick to a moving map, do the math in `onCameraMove`:

```dart @example /test/doc/map_projection.dart#project
/// Where [coordinate] is on an untilted map, in `convertToPoint`'s points.
Offset project(
  Coordinate coordinate, {
  required MKMapCamera camera,
  required Size mapSize,
  EdgeInsets layoutMargins = EdgeInsets.zero,
}) {
  double x(Coordinate c) => (c.longitude + 180) / 360;
  double y(Coordinate c) {
    final sine = sin(c.latitude * pi / 180);
    return 0.5 - log((1 + sine) / (1 - sine)) / (4 * pi);
  }

  final center = camera.centerCoordinate;
  // MapKit looks down with a vertical field of view of 30 degrees.
  final metersPerPoint =
      2 * camera.distance * tan(15 * pi / 180) / mapSize.height;
  const equator = 40075016.686; // meters
  final worldPoints =
      equator * cos(center.latitude * pi / 180) / metersPerPoint;
  var dx = x(coordinate) - x(center);
  dx -= dx.roundToDouble(); // the short way across the antimeridian
  final flat = Offset(dx, y(coordinate) - y(center)) * worldPoints;
  final heading = camera.heading * pi / 180;
  return layoutMargins.deflateRect(Offset.zero & mapSize).center +
      Offset(
        flat.dx * cos(heading) + flat.dy * sin(heading),
        flat.dy * cos(heading) - flat.dx * sin(heading),
      );
}
```

It agrees with `convertToPoint` to within 1 % of the distance from the center,
for cameras from 1.5 to 10,000 km away. Two conditions:

- The map isn't tilted: `isPitchEnabled: false`, or `pitch` 0.
- You know the margins. Set `insetsLayoutMarginsFromSafeArea: false` on the map
  and pass the same `layoutMargins` to both.

### Testing code that uses the controller

`MKMapViewController` is an interface, so the code you write against it is
unit-testable without a platform view. With mockito, where `MapPresenter` stands
for your own code and `dart run build_runner build` generates the mock:

<!-- no-compile -->

```dart
@GenerateNiceMocks([MockSpec<MKMapViewController>()])
void main() {
  test('recenters on the selected stop', () async {
    final controller = MockMKMapViewController();
    when(controller.camera).thenAnswer((_) async => someCamera);

    await MapPresenter(controller).select(stop);

    verify(controller.setCenter(stop.coordinate)).called(1);
  });
}
```

### Real touches in integration tests

`tester.tap` doesn't reach a platform view, and neither does a finger or a tool
such as `idb`: Flutter's test bindings drop the handler that tells iOS a
platform view is under the touch
([flutter/flutter#197036](https://github.com/flutter/flutter/issues/197036)).
Put it back at the start of the test:

<!-- no-compile -->

```dart
final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized()
  ..shouldPropagateDevicePointerEvents = true;
ui.PlatformDispatcher.instance.onHitTest = (request) {
  final result = HitTestResult();
  binding.hitTestInView(result, request.offset, request.view.viewId);
  return ui.HitTestResponse(
    hasPlatformView: result.path.any((e) => e.target is NativeHitTestTarget),
  );
};
```

## google_maps_flutter-style helpers

The canonical API is the MapKit mirror above. If you think in
google_maps_flutter terms, the exported `CameraConveniences` extension layers
that dialect on top — implemented purely over the canonical calls, no extra
platform surface:

```dart @example /test/doc/controller_and_errors.dart#frame
Future<void> frame(
  MKMapViewController controller,
  Set<MKPointAnnotation> annotations,
) async {
  await controller.zoomTo(14);
  await controller.zoomBy(2);
  await controller.zoomIn();
  await controller.scrollBy(80, -40);
  await controller.fitCoordinates(
    annotations.map((a) => a.coordinate),
    padding: 0.1, // 10% of the span on each side
  );
  final zoom = await controller.getZoomLevel();
}
```

Zoom levels are a Web-Mercator convenience (`MKMapCamera.withZoomLevel` /
`camera.zoomLevel`); MapKit's native unit is `distance` in meters. They ignore
the height of the map and its latitude, and read higher than the zoom of a web
map: by `log2(8102 / (viewHeight * cos(latitude)))`, 3 to 4 levels on a phone.
For a value that matches web tiles and clustering packages, use this:

```dart @example /test/doc/map_projection.dart#web-zoom
/// The zoom level a 512-px web map would show for [camera].
double webZoom(MKMapCamera camera, double mapHeight) {
  final latitude = camera.centerCoordinate.latitude * pi / 180;
  return log(146057 * mapHeight * cos(latitude) / camera.distance) / ln2;
}
```

The camera-relative helpers throw a `StateError` before the view's first layout,
and `fitCoordinates` throws an `ArgumentError` for an empty list, a negative
`padding` / `minimumSpan`, or a span they widen past what `MKCoordinateSpan`
allows (180° latitude, 360° longitude).

## Errors

Misuse fails loudly, in debug and release alike, close to its cause:

- **Invalid values** throw an `ArgumentError` from the constructor (see
  [Values, ids and updates](map-and-overlays.md#values-ids-and-updates)), or
  when `MKMapView` builds or updates with negative or non-finite
  `layoutMargins`.
- **Callbacks that could never fire** throw an `ArgumentError`: `onTap` without
  `consumeTapEvents`; `onClusterTap` without `clusterConsumesTapEvents`;
  `onDragStart` / `onDragEnd` without `isDraggable`; `onCalloutTap` without
  `calloutConsumesTapEvents` or without a `title` or `subtitle`;
  `onMapFeatureSelected` without `selectableMapFeatures`.
- **Pin settings that rule each other out** throw an `ArgumentError`:
  `consumeTapEvents` with `isDraggable`, and `isEnabled: false` with
  `consumeTapEvents`, `isDraggable` or `calloutConsumesTapEvents`.
- **Duplicate ids** in one of `MKMapView`'s sets throw an `ArgumentError` when
  the widget builds or updates.
- **iOS-only settings on macOS** throw a `MapKitUnsupportedPlatformException`
  whose `feature` names the setting.
- **Use after dispose** throws a `MapKitDisposedException` from the controller
  methods you call. Updates `MKMapView` itself had queued are simply dropped.
- **Building on the web**, Safari on an iPhone included, throws a
  `MapKitUnsupportedPlatformException`.

Native failures surface as a `MapKitPlatformException` with a stable `code` plus
the native `message` / `details`:

| Code | When |
| --- | --- |
| `snapshot-failed` | `takeSnapshot` produced no image: a tile overlay's tile failed to load, isn't an image or missed the 60-second deadline, the view needs more than 1024 tiles, a tile can't be projected onto the view, base map loading failed, the view has zero size, or the map was disposed during the snapshot |
| `look-around-failed` | the Look Around scene request failed (e.g. offline) or there is no view controller to present from |
| `unsupported-platform` | `openLookAround` on macOS |
| `duplicate-id` | `addTileOverlay` with an id already on the map |
| `invalid-icon` | annotation image bytes that don't decode, or an unknown SF Symbol |
| `unavailable-poi-category` | a `MKPointOfInterestFilter` naming a category newer than the running OS (iOS 18 / macOS 15 and iOS 27 / macOS 27 values) |
| `invalid-argument` | a zoom range or camera boundary MapKit rejects, or an `edgePadding` that leaves no room in the map |

```dart @example /test/doc/controller_and_errors.dart#snapshot
Future<void> snapshot(MKMapViewController controller) async {
  try {
    final png = await controller.takeSnapshot();
  } on MapKitPlatformException catch (e) {
    debugPrint('${e.code}: ${e.message}');
  }
}
```

Errors from declarative content (annotations, overlays, configuration) happen
while `MKMapView` pushes an update, outside any call you await, so they surface
as uncaught errors in the zone — they don't vanish. An exception thrown
synchronously by a callback for a map event (`onTap`, `onSelect`,
`onCameraMove`…) goes to `FlutterError.onError`, in every build mode; an `async`
callback's error goes to the zone like any other unawaited future.

What isn't an error is reported as a value: `openLookAround` returns `false`
when no Look Around scene exists for the coordinate, `selectAnnotation` /
`deselectAnnotation` / `removeTileOverlay` return `false` when the id isn't on
the map, and `camera` / `region` / conversions return `null` before the first
layout. Failures MKMapView reports through its delegate surface as widget
callbacks: `onDidFailToLocateUser` (most commonly missing location permission)
and `onDidFailLoadingMap` (map content failed to load, e.g. offline).

## Under the hood

The Dart↔Swift boundary is generated by
[Pigeon](https://pub.dev/packages/pigeon) direct native interop (`dart:ffi` /
`package:objective_c`) from [`pigeons/messages.dart`](../pigeons/messages.dart),
so every call is type-checked on both sides and unused bindings are tree-shaken
in release builds. Wire types keep a `Platform` prefix so the generated Swift
never shadows real MapKit symbols; public Dart names are restored via
`typedef` (e.g. `MKUserTrackingMode`). Regenerating the bindings is covered in
[CONTRIBUTING.md](../CONTRIBUTING.md).
