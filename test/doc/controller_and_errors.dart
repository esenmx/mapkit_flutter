import 'dart:math';
import 'dart:typed_data';

import 'package:mapkit_flutter/mapkit_flutter.dart';
import 'package:material_ui/material_ui.dart';

// #region tour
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
// #endregion

// #region frame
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
// #endregion

// #region sheet
Future<void> showAboveSheet(
  MKMapViewController controller,
  Iterable<Coordinate> stops, {
  required double sheetHeight,
}) => controller.fitCoordinates(
  stops,
  edgePadding: EdgeInsets.fromLTRB(24, 24, 24, sheetHeight + 24),
);
// #endregion

// #region fly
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
// #endregion

// #region snapshot
Future<void> snapshot(MKMapViewController controller) async {
  try {
    final png = await controller.takeSnapshot();
  } on MapKitPlatformException catch (e) {
    debugPrint('${e.code}: ${e.message}');
  }
}
// #endregion
