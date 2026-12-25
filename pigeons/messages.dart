// Pigeon schema for the type-safe Dart <-> Swift boundary.
//
// Regenerate after editing (outputs are checked in; never hand-edit them):
//   dart run pigeon --input pigeons/messages.dart
//   rm -f darwin/mapkit_flutter/Sources/mapkit_flutter_objc_gen/*.o
//   git ls-files -z -- '*.dart' | xargs -0 dart format
// CI regenerates and fails on any diff.
//
// Naming: every type here carries a `Platform` prefix — including enums that
// the public API re-exports via `typedef` (e.g. `MKUserTrackingMode =
// PlatformUserTrackingMode`). The prefix is load-bearing on the Swift side:
// this file generates into `messages.g.swift`, where an enum literally named
// `MKUserTrackingMode` or `CGLineCap` would shadow Apple's real types across
// the plugin module. Keep the prefix for any future addition.
//
// Error-code contract (host -> MapKitPlatformException at the controller):
//   snapshot-failed       — `takeSnapshot` could not produce image data; a tile
//                           overlay's tile failed to load or decode or missed
//                           the 60-second deadline; the view needs more than
//                           1024 tiles or can't project a tile; or the map
//                           was disposed mid-snapshot.
//   look-around-failed    — the Look Around scene request or presentation
//                           failed (a missing scene is `false`, not an error).
//   unsupported-platform  — the feature does not exist on this platform
//                           (e.g. `openLookAround` on macOS).
//   duplicate-id          — `addTileOverlay` with an id already on the map.
//   invalid-icon          — undecodable image bytes or an unknown SF Symbol.
//   unavailable-poi-category — a point-of-interest category newer than the
//                           running OS.
//   invalid-argument      — a value MapKit rejects (zoom range, boundary), or
//                           an `edgePadding` that leaves no room in the map.
// Unknown ids are reported, not ignored: select/deselect/remove return
// whether they found the object, and an update's `toChange` adds an object
// native doesn't have. Reads that need a layout return null before the first
// layout.

// TODO(P3): convert to primary constructors once pigeon reads them
// (flutter/flutter#198529). Trap until then: pigeon silently drops the
// parameters of a header primary constructor (`class PlatformX(...)`) and
// generates a field-less class. Declare fields in the class body.

import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    configDirectory: 'example/',
    dartOut: 'lib/src/messages.g.dart',
    swiftOut: 'darwin/mapkit_flutter/Sources/mapkit_flutter/messages.g.swift',
    swiftOptions: SwiftOptions(
      errorClassName: 'MapKitHostError',
      useFfi: true,
      ffiModuleName: 'mapkit_flutter',
    ),
    dartPackageName: 'mapkit_flutter',
  ),
)
// ----------------------------- Enums -----------------------------
enum PlatformMapKind { standard, hybrid, imagery }

/// Label and feature emphasis on the standard map
/// (`MKStandardMapConfiguration.EmphasisStyle`).
///
/// `standard` maps to Apple's `.default` — `default` is a Dart reserved word.
/// See: https://developer.apple.com/documentation/mapkit/mkstandardmapconfiguration/emphasisstyle
enum PlatformMapEmphasisStyle { standard, muted }

/// Flat versus realistic 3-D terrain (`MKMapConfiguration.ElevationStyle`).
/// See: https://developer.apple.com/documentation/mapkit/mkmapconfiguration/elevationstyle
enum PlatformMapElevationStyle { flat, realistic }

/// How the map camera follows the user's location (`MKUserTrackingMode`).
/// See: https://developer.apple.com/documentation/mapkit/mkusertrackingmode
enum PlatformUserTrackingMode { none, follow, followWithHeading }

/// Stroke end-cap style for an `MKPolyline` (`CGLineCap`).
/// See: https://developer.apple.com/documentation/coregraphics/cglinecap
enum PlatformLineCap { butt, round, square }

/// Stroke join style between `MKPolyline` segments (`CGLineJoin`).
/// See: https://developer.apple.com/documentation/coregraphics/cglinejoin
enum PlatformLineJoin { miter, round, bevel }

enum PlatformPOIMode { none, all, including, excluding }

/// Vertical placement of an overlay relative to the base map's own labels and
/// roads (`MKOverlayLevel`).
/// See: https://developer.apple.com/documentation/mapkit/mkoverlaylevel
enum PlatformOverlayLevel {
  /// Drawn above roads but below map labels (POIs, place names). Default.
  aboveRoads,

  /// Drawn above everything, including labels.
  aboveLabels,
}

/// Mirrors `MKPointOfInterestCategory`.
/// See: https://developer.apple.com/documentation/mapkit/mkpointofinterestcategory
enum PlatformPointOfInterestCategory {
  airport,
  amusementPark,
  aquarium,
  atm,
  bakery,
  bank,
  beach,
  brewery,
  cafe,
  campground,
  carRental,
  evCharger,
  fireStation,
  fitnessCenter,
  foodMarket,
  gasStation,
  hospital,
  hotel,
  laundry,
  library,
  marina,
  movieTheater,
  museum,
  nationalPark,
  nightlife,
  park,
  parking,
  pharmacy,
  police,
  postOffice,
  publicTransport,
  restaurant,
  restroom,
  school,
  stadium,
  store,
  theater,
  university,
  winery,
  zoo,

  // iOS 18 / macOS 15. A filter naming one on an older OS fails with
  // `unavailable-poi-category`.
  /// iOS 18 / macOS 15.
  animalService,

  /// iOS 18 / macOS 15.
  automotiveRepair,

  /// iOS 18 / macOS 15.
  baseball,

  /// iOS 18 / macOS 15.
  basketball,

  /// iOS 18 / macOS 15.
  beauty,

  /// iOS 18 / macOS 15.
  bowling,

  /// iOS 18 / macOS 15.
  castle,

  /// iOS 18 / macOS 15.
  conventionCenter,

  /// iOS 18 / macOS 15.
  distillery,

  /// iOS 18 / macOS 15.
  fairground,

  /// iOS 18 / macOS 15.
  fishing,

  /// iOS 18 / macOS 15.
  fortress,

  /// iOS 18 / macOS 15.
  golf,

  /// iOS 18 / macOS 15.
  goKart,

  /// iOS 18 / macOS 15.
  hiking,

  /// iOS 18 / macOS 15.
  kayaking,

  /// iOS 18 / macOS 15.
  landmark,

  /// iOS 18 / macOS 15.
  mailbox,

  /// iOS 18 / macOS 15.
  miniGolf,

  /// iOS 18 / macOS 15.
  musicVenue,

  /// iOS 18 / macOS 15.
  nationalMonument,

  /// iOS 18 / macOS 15.
  planetarium,

  /// iOS 18 / macOS 15.
  rockClimbing,

  /// iOS 18 / macOS 15.
  rvPark,

  /// iOS 18 / macOS 15.
  skatePark,

  /// iOS 18 / macOS 15.
  skating,

  /// iOS 18 / macOS 15.
  skiing,

  /// iOS 18 / macOS 15.
  soccer,

  /// iOS 18 / macOS 15.
  spa,

  /// iOS 18 / macOS 15.
  surfing,

  /// iOS 18 / macOS 15.
  swimming,

  /// iOS 18 / macOS 15.
  tennis,

  /// iOS 18 / macOS 15.
  volleyball,

  // iOS 27 / macOS 27, appended so earlier wire indices stay put. A filter
  // naming one on an older OS fails with `unavailable-poi-category`.
  /// iOS 27 / macOS 27.
  airportTerminal,

  /// iOS 27 / macOS 27.
  automotiveDealership,

  /// iOS 27 / macOS 27.
  commercialVehicleDealership,

  /// iOS 27 / macOS 27.
  informationBooth,

  /// iOS 27 / macOS 27.
  motorbikeDealership,

  /// iOS 27 / macOS 27.
  picnicArea,

  /// iOS 27 / macOS 27.
  rangerStation,

  /// iOS 27 / macOS 27.
  restArea,

  /// iOS 27 / macOS 27.
  scenicView,

  /// iOS 27 / macOS 27.
  ticketOffice,

  /// iOS 27 / macOS 27.
  visitorCenter,
}

/// Map features the user can select (`MKMapFeatureOptions`).
/// See: https://developer.apple.com/documentation/mapkit/mkmapfeatureoptions
enum PlatformMapFeatureOptions {
  pointsOfInterest,
  territories,
  physicalFeatures,
}

enum PlatformAnnotationIconType { marker, image }

/// The shape MapKit uses to tell whether an annotation collides with others
/// (`MKAnnotationView.CollisionMode`).
/// See: https://developer.apple.com/documentation/mapkit/mkannotationview/collisionmode-swift.enum
enum PlatformAnnotationViewCollisionMode {
  /// MapKit's own choice for this kind of annotation. Default.
  automatic,

  /// The whole rectangle of the annotation view.
  rectangle,

  /// A circle inscribed in the rectangle of the annotation view.
  circle,

  /// Collides with nothing.
  none,
}

/// MKMapFeatureAnnotation.FeatureType.
enum PlatformMapFeatureType { pointOfInterest, territory, physicalFeature }

// ----------------------------- Data classes -----------------------------

class PlatformCoordinate {
  new({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;
}

class PlatformCoordinateSpan {
  new({required this.latitudeDelta, required this.longitudeDelta});

  final double latitudeDelta;
  final double longitudeDelta;
}

class PlatformCoordinateRegion {
  new({required this.center, required this.span});

  final PlatformCoordinate center;
  final PlatformCoordinateSpan span;
}

/// Mirrors `MKMapCamera`: [distance] is `centerCoordinateDistance` in meters.
class PlatformMapCamera {
  new({
    required this.centerCoordinate,
    required this.distance,
    required this.heading,
    required this.pitch,
  });

  final PlatformCoordinate centerCoordinate;
  final double distance;
  final double heading;
  final double pitch;
}

class PlatformPoint {
  new({required this.x, required this.y});

  final double x;
  final double y;
}

/// Edge insets in logical points (`UIEdgeInsets`).
class PlatformEdgeInsets {
  new({
    required this.top,
    required this.left,
    required this.bottom,
    required this.right,
  });

  final double top;
  final double left;
  final double bottom;
  final double right;
}

/// Discriminated union of the `MKAnnotationIcon` variants. Only the fields
/// relevant to [type] are non-null.
class PlatformAnnotationIcon {
  new({
    required this.type,
    this.markerTintArgb,
    this.glyphText,
    this.glyphSystemImage,
    this.glyphTintArgb,
    this.imageBytes,
    this.imagePixelRatio,
  });

  final PlatformAnnotationIconType type;

  /// `MKMarkerAnnotationView.markerTintColor` (ARGB) for the `marker` variant.
  final int? markerTintArgb;

  /// `MKMarkerAnnotationView.glyphText` for the `marker` variant.
  final String? glyphText;

  /// SF Symbol name for `MKMarkerAnnotationView.glyphImage`.
  final String? glyphSystemImage;

  /// `MKMarkerAnnotationView.glyphTintColor` (ARGB).
  final int? glyphTintArgb;

  /// Raw PNG bytes for the `image` variant (`MKAnnotationView.image`).
  final Uint8List? imageBytes;

  /// Pixels per logical point in [imageBytes] (`UIImage(data:scale:)`).
  final double? imagePixelRatio;
}

class PlatformAnnotation {
  new({
    required this.id,
    required this.coordinate,
    required this.icon,
    required this.calloutConsumesTapEvents,
    required this.consumeTapEvents,
    required this.isEnabled,
    required this.alpha,
    required this.anchorPointX,
    required this.anchorPointY,
    required this.isDraggable,
    required this.isHidden,
    required this.zPriority,
    required this.collisionMode,
    this.title,
    this.subtitle,
    this.clusteringIdentifier,
    this.displayPriority,
    this.spokenLabel,
  });

  final String id;
  final PlatformCoordinate coordinate;
  final PlatformAnnotationIcon icon;
  final String? title;
  final String? subtitle;
  final bool calloutConsumesTapEvents;
  final bool consumeTapEvents;
  final bool isEnabled;
  final double alpha;
  final double anchorPointX;
  final double anchorPointY;
  final bool isDraggable;
  final bool isHidden;
  final double zPriority;
  final String? clusteringIdentifier;
  final PlatformAnnotationViewCollisionMode collisionMode;

  /// `MKAnnotationView.displayPriority`; null keeps MapKit's default.
  final double? displayPriority;

  /// `accessibilityLabel` in the public API. Pigeon generates an `NSObject`
  /// subclass from this class, and UIKit already declares that name on every
  /// `NSObject`.
  final String? spokenLabel;
}

class PlatformPolyline {
  new({
    required this.id,
    required this.coordinates,
    required this.strokeColorArgb,
    required this.lineWidth,
    required this.lineCap,
    required this.lineJoin,
    required this.isHidden,
    required this.consumeTapEvents,
    required this.isGeodesic,
    required this.level,
    required this.zIndex,
    this.lineDashPattern,
    this.gradientColorsArgb,
  });

  final String id;
  final List<PlatformCoordinate> coordinates;
  final int strokeColorArgb;
  final double lineWidth;
  final PlatformLineCap lineCap;
  final PlatformLineJoin lineJoin;
  final bool isHidden;
  final bool consumeTapEvents;
  final bool isGeodesic;
  final PlatformOverlayLevel level;
  final int zIndex;

  /// Alternating dash/gap lengths in points (`lineDashPattern`).
  final List<double>? lineDashPattern;

  /// When non-empty, renders with `MKGradientPolylineRenderer` spreading these
  /// ARGB colors evenly across the line.
  final List<int>? gradientColorsArgb;
}

class PlatformPolygon {
  new({
    required this.id,
    required this.coordinates,
    required this.interiorPolygons,
    required this.fillColorArgb,
    required this.strokeColorArgb,
    required this.lineWidth,
    required this.zIndex,
    required this.isHidden,
    required this.consumeTapEvents,
    required this.level,
  });

  final String id;
  final List<PlatformCoordinate> coordinates;
  final List<List<PlatformCoordinate>> interiorPolygons;
  final int fillColorArgb;
  final int strokeColorArgb;
  final double lineWidth;
  final int zIndex;
  final bool isHidden;
  final bool consumeTapEvents;
  final PlatformOverlayLevel level;
}

class PlatformCircle {
  new({
    required this.id,
    required this.center,
    required this.radius,
    required this.fillColorArgb,
    required this.strokeColorArgb,
    required this.lineWidth,
    required this.zIndex,
    required this.isHidden,
    required this.consumeTapEvents,
    required this.level,
  });

  final String id;
  final PlatformCoordinate center;
  final double radius;
  final int fillColorArgb;
  final int strokeColorArgb;
  final double lineWidth;
  final int zIndex;
  final bool isHidden;
  final bool consumeTapEvents;
  final PlatformOverlayLevel level;
}

class PlatformTileOverlay {
  new({
    required this.id,
    required this.urlTemplate,
    required this.minimumZ,
    required this.maximumZ,
    required this.tileSize,
    required this.canReplaceMapContent,
    required this.alpha,
    required this.level,
  });

  final String id;
  final String urlTemplate;
  final int minimumZ;
  final int maximumZ;
  final int tileSize;
  final bool canReplaceMapContent;
  final double alpha;
  final PlatformOverlayLevel level;
}

class PlatformPointOfInterestFilter {
  new({required this.mode, required this.categories});

  final PlatformPOIMode mode;

  /// Only meaningful for [PlatformPOIMode.including] /
  /// [PlatformPOIMode.excluding].
  final List<PlatformPointOfInterestCategory> categories;
}

/// Mirrors `MKMapView.CameraZoomRange` — distances in meters.
class PlatformCameraZoomRange {
  new({this.minCenterCoordinateDistance, this.maxCenterCoordinateDistance});

  final double? minCenterCoordinateDistance;
  final double? maxCenterCoordinateDistance;
}

class PlatformMapConfiguration {
  new({
    required this.kind,
    required this.emphasisStyle,
    required this.elevationStyle,
    required this.showsTraffic,
    required this.showsCompass,
    required this.showsScale,
    required this.showsUserLocation,
    required this.showsUserTrackingButton,
    required this.userTrackingMode,
    required this.insetsLayoutMarginsFromSafeArea,
    required this.isRotateEnabled,
    required this.isScrollEnabled,
    required this.isZoomEnabled,
    required this.isPitchEnabled,
    required this.clusterConsumesTapEvents,
    required this.selectableMapFeatures,
    this.pointOfInterestFilter,
    this.cameraZoomRange,
    this.cameraBoundary,
    this.layoutMargins,
  });

  final PlatformMapKind kind;
  final PlatformMapEmphasisStyle emphasisStyle;
  final PlatformMapElevationStyle elevationStyle;
  final bool showsTraffic;
  final bool showsCompass;
  final bool showsScale;
  final bool showsUserLocation;
  final bool showsUserTrackingButton;
  final PlatformUserTrackingMode userTrackingMode;
  final bool insetsLayoutMarginsFromSafeArea;
  final bool isRotateEnabled;
  final bool isScrollEnabled;
  final bool isZoomEnabled;
  final bool isPitchEnabled;
  final bool clusterConsumesTapEvents;
  final List<PlatformMapFeatureOptions> selectableMapFeatures;
  final PlatformPointOfInterestFilter? pointOfInterestFilter;
  final PlatformCameraZoomRange? cameraZoomRange;
  final PlatformCoordinateRegion? cameraBoundary;
  final PlatformEdgeInsets? layoutMargins;
}

/// Mirrors `MKMapSnapshotter.Options` plus plugin-drawn annotation/overlay
/// toggles.
class PlatformSnapshotOptions {
  new({
    required this.showsPointsOfInterest,
    required this.showsAnnotations,
    required this.showsOverlays,
  });

  final bool showsPointsOfInterest;
  final bool showsAnnotations;
  final bool showsOverlays;
}

class PlatformMapViewCreationParams {
  new({
    required this.initialCamera,
    required this.configuration,
    required this.annotations,
    required this.polylines,
    required this.polygons,
    required this.circles,
  });

  /// Null keeps the map's camera: a retry of a rejected `initialize` must not
  /// undo a camera move native accepted in between.
  final PlatformMapCamera? initialCamera;
  final PlatformMapConfiguration configuration;
  final List<PlatformAnnotation> annotations;
  final List<PlatformPolyline> polylines;
  final List<PlatformPolygon> polygons;
  final List<PlatformCircle> circles;
}

/// A selected map feature (`MKMapFeatureAnnotation`).
class PlatformMapFeature {
  new({
    required this.featureType,
    required this.coordinate,
    this.title,
    this.pointOfInterestCategory,
  });

  final PlatformMapFeatureType featureType;
  final PlatformCoordinate coordinate;
  final String? title;
  final PlatformPointOfInterestCategory? pointOfInterestCategory;
}

// ----------------------------- APIs -----------------------------

/// Flutter -> host. One instance per platform view, keyed by the view id via
/// Pigeon's `messageChannelSuffix`.
@HostApi()
abstract class MapKitHostApi {
  /// Pushes the full initial state immediately after the platform view is
  /// created.
  void initialize(PlatformMapViewCreationParams params);

  // Pigeon API methods don't support named parameters, so the `animated`
  // bools below must stay positional.

  /// `MKMapView.setCamera(_:animated:)`.
  void setCamera(PlatformMapCamera camera, bool animated);

  /// `MKMapView.setRegion(_:animated:)`, or
  /// `MKMapView.setVisibleMapRect(_:edgePadding:animated:)` when an edge of
  /// [edgePadding] isn't zero. Throws: `invalid-argument`.
  void setRegion(
    PlatformCoordinateRegion region,
    PlatformEdgeInsets edgePadding,
    bool animated,
  );

  /// `MKMapView.setCenter(_:animated:)`.
  void setCenter(PlatformCoordinate coordinate, bool animated);

  /// `MKMapView.camera`; null before the first layout.
  PlatformMapCamera? getCamera();

  /// `MKMapView.region`; null before the first layout.
  PlatformCoordinateRegion? getRegion();

  /// `MKMapView.convert(_:toPointTo:)`.
  PlatformPoint? convertToPoint(PlatformCoordinate coordinate);

  /// `MKMapView.convert(_:toCoordinateFrom:)`.
  PlatformCoordinate? convertToCoordinate(PlatformPoint point);

  void updateAnnotations(
    List<PlatformAnnotation> toAdd,
    List<PlatformAnnotation> toChange,
    List<String> idsToRemove,
  );
  void updatePolylines(
    List<PlatformPolyline> toAdd,
    List<PlatformPolyline> toChange,
    List<String> idsToRemove,
  );
  void updatePolygons(
    List<PlatformPolygon> toAdd,
    List<PlatformPolygon> toChange,
    List<String> idsToRemove,
  );
  void updateCircles(
    List<PlatformCircle> toAdd,
    List<PlatformCircle> toChange,
    List<String> idsToRemove,
  );

  void updateMapConfiguration(PlatformMapConfiguration configuration);

  /// `MKMapView.selectAnnotation(_:animated:)`; false when the id is not on
  /// the map or the annotation is hidden.
  bool selectAnnotation(String annotationId);

  /// `MKMapView.deselectAnnotation(_:animated:)`; false when the id is not on
  /// the map.
  bool deselectAnnotation(String annotationId);

  bool isAnnotationSelected(String annotationId);

  /// Throws: `snapshot-failed`.
  // @asyncCallback, not @async: pigeon's async-throws host handlers capture the non-Sendable api/reply in a Task, which Swift 6 rejects.
  @asyncCallback
  Uint8List takeSnapshot(PlatformSnapshotOptions options);

  /// False when no scene exists. Throws: `look-around-failed`,
  /// `unsupported-platform` (macOS).
  // @asyncCallback, not @async: pigeon's async-throws host handlers capture the non-Sendable api/reply in a Task, which Swift 6 rejects.
  @asyncCallback
  bool openLookAround(PlatformCoordinate coordinate);

  /// Throws: `duplicate-id`.
  void addTileOverlay(PlatformTileOverlay overlay);

  /// False when no tile overlay with this id is on the map.
  bool removeTileOverlay(String tileOverlayId);

  /// Tears down the native view: removes this host's channel handlers,
  /// detaches the map delegate, stops location updates.
  void dispose();
}

/// Host -> Flutter. One instance per platform view, keyed by view id.
@FlutterApi()
abstract class MapKitFlutterApi {
  void onCameraMoveStarted();
  void onCameraMove(PlatformMapCamera camera);
  void onCameraIdle();

  /// `MKMapViewDelegate.mapView(_:didChange:animated:)` — e.g. MapKit drops
  /// to `none` when the user pans.
  void onUserTrackingModeChanged(PlatformUserTrackingMode mode);

  /// `MKMapViewDelegate.mapView(_:didSelect:)` for a Flutter annotation.
  void onAnnotationSelect(String annotationId);

  /// `MKMapViewDelegate.mapView(_:didDeselect:)` for a Flutter annotation.
  void onAnnotationDeselect(String annotationId);

  /// A tap on an annotation whose `consumeTapEvents` is set.
  void onAnnotationTap(String annotationId);

  /// A tap on a cluster while `clusterConsumesTapEvents` is set: the ids of its
  /// members, in no particular order.
  void onClusterTap(List<String> annotationIds);

  /// A selected `MKMapFeatureAnnotation` (iOS).
  void onMapFeatureSelected(PlatformMapFeature feature);

  void onAnnotationDragStart(
    String annotationId,
    PlatformCoordinate coordinate,
  );
  void onAnnotationDragEnd(String annotationId, PlatformCoordinate coordinate);
  void onCalloutTap(String annotationId);
  void onPolylineTap(String polylineId);
  void onPolygonTap(String polygonId);
  void onCircleTap(String circleId);
  void onMapTap(PlatformCoordinate coordinate);
  void onMapLongPress(PlatformCoordinate coordinate);

  /// `MKMapViewDelegate.mapViewDidFailLoadingMap(_:withError:)`.
  void onDidFailLoadingMap(String error);

  /// `MKMapViewDelegate.mapView(_:didFailToLocateUserWithError:)`.
  void onDidFailToLocateUser(String error);
}
