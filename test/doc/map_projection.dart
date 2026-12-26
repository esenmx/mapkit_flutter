import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:mapkit_flutter/mapkit_flutter.dart';

// #region project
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
// #endregion

// #region web-zoom
/// The zoom level a 512-px web map would show for [camera].
double webZoom(MKMapCamera camera, double mapHeight) {
  final latitude = camera.centerCoordinate.latitude * pi / 180;
  return log(146057 * mapHeight * cos(latitude) / camera.distance) / ln2;
}
// #endregion
