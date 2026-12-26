import 'dart:math';

import 'package:checks/checks.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapkit_flutter/mapkit_flutter.dart';

import 'doc/map_projection.dart';

const _mapSize = Size(402, 874);

/// `camera` and `convertToPoint` as MapKit answered on an iPhone 17 simulator
/// with iOS 27: camera (latitude, distance, heading) at longitude 13, bottom
/// layout margin, a coordinate and its point.
const List<
  ({
    (double, double, double) camera,
    double bottom,
    (double, double) at,
    (double, double) point,
  })
>
_recorded = [
  (
    camera: (0, 1500, 0),
    bottom: 0,
    at: (0.0004957, 13.000661),
    point: (280.46, 377.4),
  ),
  (
    camera: (0, 50000, 0),
    bottom: 0,
    at: (0.0165241, 13.0220322),
    point: (280.46, 377.4),
  ),
  (
    camera: (0, 1500, 40),
    bottom: 0,
    at: (0.0004957, 13.000661),
    point: (223.56, 340.27),
  ),
  (
    camera: (0, 50000, 40),
    bottom: 0,
    at: (0.0165241, 13.0220322),
    point: (223.56, 340.27),
  ),
  (
    camera: (52, 1500, 0),
    bottom: 0,
    at: (52.0004957, 13.0010736),
    point: (280.96, 377.03),
  ),
  (
    camera: (52, 50000, 0),
    bottom: 0,
    at: (52.0165241, 13.0357862),
    point: (280.96, 377.02),
  ),
  (
    camera: (52, 1500, 40),
    bottom: 0,
    at: (52.0004957, 13.0010736),
    point: (223.7, 339.67),
  ),
  (
    camera: (52, 50000, 40),
    bottom: 0,
    at: (52.0165241, 13.0357862),
    point: (223.7, 339.66),
  ),
  (
    camera: (0, 1500, 0),
    bottom: 300,
    at: (0.0004957, 13.000661),
    point: (280.46, 227.4),
  ),
  (
    camera: (0, 50000, 0),
    bottom: 300,
    at: (0.0165241, 13.0220322),
    point: (280.46, 227.4),
  ),
  (
    camera: (0, 1500, 40),
    bottom: 300,
    at: (0.0004957, 13.000661),
    point: (223.56, 190.27),
  ),
  (
    camera: (0, 50000, 40),
    bottom: 300,
    at: (0.0165241, 13.0220322),
    point: (223.56, 190.27),
  ),
  (
    camera: (52, 1500, 0),
    bottom: 300,
    at: (52.0004957, 13.0010736),
    point: (280.96, 227.03),
  ),
  (
    camera: (52, 50000, 0),
    bottom: 300,
    at: (52.0165241, 13.0357862),
    point: (280.96, 227.02),
  ),
  (
    camera: (52, 1500, 40),
    bottom: 300,
    at: (52.0004957, 13.0010736),
    point: (223.7, 189.67),
  ),
  (
    camera: (52, 50000, 40),
    bottom: 300,
    at: (52.0165241, 13.0357862),
    point: (223.7, 189.66),
  ),
  (
    camera: (52, 10000000, 0),
    bottom: 0,
    at: (68.5241479, 27.3144881),
    point: (360.92, 55.2),
  ),
];

void main() {
  group("project matches MapKit's convertToPoint", () {
    for (final (:camera, :bottom, :at, :point) in _recorded) {
      final (latitude, distance, heading) = camera;
      test('at $latitude°, $distance m, heading $heading, margin $bottom', () {
        final margins = EdgeInsets.only(bottom: bottom);
        final recorded = Offset(point.$1, point.$2);
        final ours = project(
          .new(latitude: at.$1, longitude: at.$2),
          camera: .new(
            centerCoordinate: .new(latitude: latitude, longitude: 13),
            distance: distance,
            heading: heading,
          ),
          mapSize: _mapSize,
          layoutMargins: margins,
        );

        // Within 1 % of the distance from the center, as the guide says.
        final center = margins.deflateRect(Offset.zero & _mapSize).center;
        check((recorded - center).distance).isGreaterThan(90);
        check((ours - recorded).distance)
            .isLessThan((recorded - center).distance / 100);
      });
    }
  });

  group('webZoom', () {
    for (final latitude in <double>[0, 52]) {
      final camera = MKMapCamera(
        centerCoordinate: .new(latitude: latitude, longitude: 13),
        distance: 20000,
      );
      final zoom = webZoom(camera, _mapSize.height);

      test('is the zoom of the 512-px world project draws at $latitude°', () {
        double x(double longitude) => project(
          .new(latitude: latitude, longitude: longitude),
          camera: camera,
          mapSize: _mapSize,
        ).dx;

        final degree = 512 * pow(2, zoom) / 360;
        check(x(13.5) - x(12.5)).isCloseTo(degree, degree * 1e-4);
      });

      test('zoomLevel reads as far above it as its docs say, $latitude°', () {
        final above =
            log(8102 / (_mapSize.height * cos(latitude * pi / 180))) / ln2;
        check(camera.zoomLevel - zoom).isCloseTo(above, 0.001);
      });
    }
  });
}
