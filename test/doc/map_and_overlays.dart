import 'dart:typed_data';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:mapkit_flutter/mapkit_flutter.dart';
import 'package:material_ui/material_ui.dart';

// #region untitled
MKPointAnnotation untitled(MKPointAnnotation annotation) =>
    annotation.copyWith(title: null);
// #endregion

// #region campus-map
MKMapView campusMap({
  required MKMapCamera camera,
  required MKCoordinateRegion campus,
  required MKUserTrackingMode trackingMode,
  required ValueChanged<MKUserTrackingMode> onTrackingModeChanged,
}) {
  return MKMapView(
    initialCamera: camera,
    preferredConfiguration: MKStandardMapConfiguration(
      elevationStyle: MKMapElevationStyle.realistic,
      // `standard` is Apple's `.default`, a reserved word in Dart.
      emphasisStyle: MKMapEmphasisStyle.muted,
      pointOfInterestFilter: MKPointOfInterestFilter.including(const [
        MKPointOfInterestCategory.cafe,
        MKPointOfInterestCategory.park,
      ]),
      showsTraffic: true,
    ),
    // MKHybridMapConfiguration() / MKImageryMapConfiguration() likewise.
    isRotateEnabled: false,
    isPitchEnabled: false,
    showsCompass: false,
    showsScale: true,
    showsUserLocation: true,
    showsUserTrackingButton: true,
    // Applied when it changes. MapKit drops back to `none` when the user
    // pans: store the reported mode so the next rebuild matches.
    userTrackingMode: trackingMode,
    onUserTrackingModeChanged: onTrackingModeChanged,
    cameraZoomRange: MKCameraZoomRange(
      minCenterCoordinateDistance: 500, // meters
      maxCenterCoordinateDistance: 100000,
    ),
    cameraBoundary: campus, // keeps the camera center inside
    // iOS only: throws on macOS.
    selectableMapFeatures: const {MKMapFeatureOptions.pointsOfInterest},
    onMapFeatureSelected: (feature) => debugPrint('Selected ${feature.title}'),
    layoutMargins: const EdgeInsets.only(bottom: 240),
  );
}
// #endregion

// #region places
Future<Set<MKPointAnnotation>> places({
  required BuildContext context,
  required Coordinate home,
  required Coordinate cafe,
  required Coordinate shop,
  required Coordinate friend,
  required Coordinate applePark,
  required Uint8List avatarPng,
}) async {
  final pin = await MKAnnotationIcon.asset('assets/pin.png');
  return {
    // System balloon marker (MKMarkerAnnotationView).
    MKPointAnnotation(id: const MKAnnotationId('home'), coordinate: home),

    // Tinted marker with an SF Symbol glyph.
    MKPointAnnotation(
      id: const MKAnnotationId('cafe'),
      coordinate: cafe,
      icon: const MKAnnotationIcon.marker(
        markerTintColor: Colors.brown,
        systemImage: 'cup.and.saucer.fill',
        glyphTintColor: Colors.white,
      ),
    ),

    // Custom image from an asset, loaded above.
    MKPointAnnotation(
      id: const MKAnnotationId('shop'),
      coordinate: shop,
      icon: pin,
    ),

    // Fully custom marker: the PNG bytes of a rendered Flutter widget
    // (e.g. captured with RenderRepaintBoundary.toImage).
    MKPointAnnotation(
      id: const MKAnnotationId('friend'),
      coordinate: friend,
      icon: MKAnnotationIcon.image(avatarPng),
    ),

    // Callout, selection and drag.
    MKPointAnnotation(
      id: const MKAnnotationId('apple-park'),
      coordinate: applePark,
      title: 'Apple Park',
      subtitle: 'One Apple Park Way',
      calloutConsumesTapEvents: true, // iOS only; onCalloutTap needs it
      onCalloutTap: () => Navigator.pushNamed(context, '/details'),
      onSelect: () => debugPrint('selected'), // tap or selectAnnotation
      onDeselect: () => debugPrint('deselected'),
      isDraggable: true,
      onDragEnd: (coordinate) => debugPrint('dropped at $coordinate'),
    ),
  };
}
// #endregion

// #region pin-tap
MKPointAnnotation stop(Coordinate coordinate, VoidCallback open) {
  return MKPointAnnotation(
    id: const MKAnnotationId('stop'),
    coordinate: coordinate,
    consumeTapEvents: true, // onTap needs it
    onTap: open, // as the finger lifts
  );
}
// #endregion

// #region cluster-tap
class const StopsMap({
  required final MKMapCamera camera,
  required final Set<MKPointAnnotation> stops, // one clusteringIdentifier
  super.key,
}) extends StatefulWidget {
  @override
  State<StopsMap> createState() => _StopsMapState();
}

class _StopsMapState extends State<StopsMap> {
  MKMapViewController? _controller;

  void _showStops(Set<MKAnnotationId> ids) => _controller?.fitCoordinates([
    for (final stop in widget.stops)
      if (ids.contains(stop.id)) stop.coordinate,
  ], edgePadding: const EdgeInsets.all(48));

  @override
  Widget build(BuildContext context) {
    return MKMapView(
      initialCamera: widget.camera,
      annotations: widget.stops,
      clusterConsumesTapEvents: true, // onClusterTap needs it
      onClusterTap: _showStops,
      onMapCreated: (controller) => _controller = controller,
    );
  }
}
// #endregion

// #region widget-icon
class const FriendMap({
  required final MKMapCamera camera,
  required final Widget avatar,
  super.key,
}) extends StatefulWidget {
  @override
  State<FriendMap> createState() => _FriendMapState();
}

class _FriendMapState extends State<FriendMap> {
  final GlobalKey _avatarKey = GlobalKey();
  MKAnnotationIcon? _icon; // kept, so a rebuild compares no image bytes

  @override
  void initState() {
    super.initState();
    _capture();
  }

  Future<void> _capture() async {
    await WidgetsBinding.instance.endOfFrame;
    final boundary = _avatarKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary || !mounted) return;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final image = await boundary.toImage(pixelRatio: ratio);
    final data = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    if (data == null || !mounted) return;
    final png = Uint8List.sublistView(data);
    setState(() {
      _icon = MKAnnotationIcon.image(png, imagePixelRatio: ratio);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Behind the map: painted, but not seen. Offstage doesn't paint.
        RepaintBoundary(key: _avatarKey, child: widget.avatar),
        Positioned.fill(
          child: MKMapView(
            initialCamera: widget.camera,
            annotations: {
              if (_icon case final icon?)
                MKPointAnnotation(
                  id: const MKAnnotationId('friend'),
                  coordinate: widget.camera.centerCoordinate,
                  icon: icon,
                ),
            },
          ),
        ),
      ],
    );
  }
}
// #endregion

// #region overlays
MKMapView overlays({
  required MKMapCamera camera,
  required List<Coordinate> route,
  required Coordinate sfo,
  required Coordinate nrt,
  required List<Coordinate> zone,
  required List<Coordinate> courtyard,
  required Coordinate store,
}) {
  return MKMapView(
    initialCamera: camera,
    polylines: {
      MKPolyline(
        id: const MKPolylineId('route'),
        coordinates: route,
        strokeColor: Colors.blue,
        lineWidth: 6,
        lineDashPattern: const [6, 3], // dash and gap lengths in points
        lineCap: CGLineCap.butt, // flat dash ends
        level: MKOverlayLevel.aboveLabels,
        consumeTapEvents: true, // capture taps…
        onTap: () => debugPrint('route'), // …to receive them
      ),
      // Great-circle path, densified natively by MKGeodesicPolyline.
      MKPolyline.geodesic(
        id: const MKPolylineId('sfo-nrt'),
        coordinates: [sfo, nrt],
        lineWidth: 4,
        // Two or more colors; replaces strokeColor.
        gradientColors: const [Colors.green, Colors.red],
      ),
    },
    polygons: {
      MKPolygon(
        id: const MKPolygonId('zone'),
        coordinates: zone,
        interiorPolygons: [courtyard], // holes, as in MKPolygon
        fillColor: Colors.red.withValues(alpha: 0.3),
        strokeColor: Colors.red,
        lineWidth: 2,
      ),
    },
    circles: {
      MKCircle(
        id: const MKCircleId('radius'),
        center: store,
        radius: 500, // meters
      ),
    },
  );
}
// #endregion

// #region tile-overlay
Future<void> addOsm(MKMapViewController controller) async {
  await controller.addTileOverlay(
    MKTileOverlay(
      id: const MKTileOverlayId('osm'),
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    ),
  );
  final removed = await controller.removeTileOverlay(
    const MKTileOverlayId('osm'),
  );
}
// #endregion
