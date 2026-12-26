import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

import 'package:mapkit_flutter/src/_internal/copy_with_keep.dart';
import 'package:mapkit_flutter/src/_internal/validate.dart';
import 'package:mapkit_flutter/src/cl_location_coordinate_2d.dart';
import 'package:mapkit_flutter/src/map_item_id.dart';
import 'package:mapkit_flutter/src/messages.g.dart';
import 'package:mapkit_flutter/src/mk_annotation_icon.dart';
import 'package:mapkit_flutter/src/mk_enums.dart';

/// Typed identifier for an [MKPointAnnotation].
typedef MKAnnotationId = MapItemId<MKPointAnnotation>;

/// A pin or custom marker at a geographical [coordinate], mirroring
/// `MKPointAnnotation` ([coordinate], [title], [subtitle]) with its
/// `MKAnnotationView` presentation merged in ([icon], [alpha], [isDraggable],
/// [zPriority]…) — Flutter is declarative, so there is no separate view
/// object to configure.
/// See: https://developer.apple.com/documentation/mapkit/mkpointannotation
@immutable
final class MKPointAnnotation({
  /// Unique identifier used to diff this annotation across rebuilds.
  required final MKAnnotationId id,

  /// Geographical position of the annotation.
  required final CLLocationCoordinate2D coordinate,

  /// Visual appearance of the annotation view.
  final MKAnnotationIcon icon = const .marker(),

  /// Title (`MKAnnotation.title`). A system marker draws it as a label under
  /// the pin, and shows a callout bubble only with a [subtitle] or
  /// [calloutConsumesTapEvents]; an image icon always shows it in a bubble.
  final String? title,

  /// Callout subtitle (`MKAnnotation.subtitle`).
  final String? subtitle,

  /// What a screen reader says for the annotation, instead of its [title].
  final String? accessibilityLabel,

  /// View opacity in `[0, 1]`.
  final double alpha = 1.0,

  /// Normalized anchor within the icon image (`MKAnnotationView.anchorPoint`
  /// on iOS, the equivalent `centerOffset` on macOS): `(0.5, 1)` pins the
  /// bottom-center to [coordinate]. Applies to [MKAnnotationIcon.image]
  /// icons; system markers anchor themselves.
  final Offset anchorPoint = const .new(0.5, 1),

  /// Whether the user can drag the annotation
  /// (`MKAnnotationView.isDraggable`). [onDragStart] and [onDragEnd] require
  /// it.
  ///
  /// MapKit drags only an annotation that is already selected: tap it, then
  /// press for a moment and move. A finger or pointer that moves at once pans
  /// the map instead. It can't be combined with [consumeTapEvents], with which
  /// a tap doesn't select. On macOS, a press on such an annotation never calls
  /// `MKMapView.onLongPress`.
  final bool isDraggable = false,

  /// Whether the annotation view is hidden on the map.
  final bool isHidden = false,

  /// Display priority for overlap stacking
  /// (`MKAnnotationView.zPriority`); MapKit's default is 500
  /// (`.defaultUnselected`), higher floats above. It only orders annotations
  /// that are shown; [displayPriority] decides which ones are.
  final double zPriority = 500,

  /// Which annotation stays when some collide on screen
  /// (`MKAnnotationView.displayPriority`), in `[0, 1000]`: MapKit hides the
  /// ones with a lower priority, and never hides one at 1000.
  ///
  /// `null` means MapKit's default, which is 1000 for an image and lower for a
  /// marker: that is why markers disappear where they crowd and images don't.
  final double? displayPriority,

  /// The shape MapKit tests for collisions with other annotations
  /// (`MKAnnotationView.collisionMode`). `automatic` is MapKit's own choice for
  /// this kind of [icon].
  final MKAnnotationViewCollisionMode collisionMode = .automatic,

  /// Annotations sharing the same `clusteringIdentifier` cluster together
  /// when they're close on screen (`MKAnnotationView.clusteringIdentifier`).
  /// `null` means the annotation never clusters.
  final String? clusteringIdentifier,

  /// Whether the annotation takes touches (`MKAnnotationView.isEnabled`).
  ///
  /// `false` lets them through to the annotation, overlay or map below, for
  /// example where an image is see-through. Such an annotation can't also have
  /// [consumeTapEvents], [isDraggable] or [calloutConsumesTapEvents], but
  /// `MKMapViewController.selectAnnotation` still selects it.
  final bool isEnabled = true,

  /// Whether taps on the annotation go to [onTap] instead of selecting it.
  /// `MKMapViewController.selectAnnotation` still selects it. It can't be
  /// combined with [isDraggable].
  final bool consumeTapEvents = false,

  /// Called for every tap on the annotation, as the finger lifts; requires
  /// [consumeTapEvents].
  ///
  /// A double tap is two taps, and doesn't zoom the map. A long press is no
  /// tap: it goes to `MKMapView.onLongPress`. On macOS, a click held for 0.25
  /// to 0.5 seconds is both.
  final VoidCallback? onTap,

  /// Whether taps on the callout bubble are captured and reported to
  /// [onCalloutTap]. iOS only: `MKMapView` throws a
  /// `MapKitUnsupportedPlatformException` for `true` on macOS, which shows
  /// MapKit's default callout.
  final bool calloutConsumesTapEvents = false,

  /// Called when the callout bubble is tapped, not the pin under it; requires
  /// [calloutConsumesTapEvents] and a [title] or [subtitle], without which
  /// MapKit shows no callout. iOS only.
  final VoidCallback? onCalloutTap,

  /// Called with the starting coordinate when a drag begins; requires
  /// [isDraggable].
  final ValueChanged<CLLocationCoordinate2D>? onDragStart,

  /// Called with the final coordinate when a drag ends; requires
  /// [isDraggable].
  final ValueChanged<CLLocationCoordinate2D>? onDragEnd,

  /// `mapView(_:didSelect:)` — the user tapped the annotation, or
  /// `MKMapViewController.selectAnnotation` selected it.
  ///
  /// A tap arrives about half a second after the finger lifts, because MapKit
  /// first rules out a double tap; use [onTap] to react at once.
  final VoidCallback? onSelect,

  /// `mapView(_:didDeselect:)`.
  final VoidCallback? onDeselect,
}) {
  /// Creates a point annotation at [coordinate].
  ///
  /// Throws [ArgumentError] when [alpha] is outside `[0, 1]`,
  /// [displayPriority] outside `[0, 1000]`, when [anchorPoint] or [zPriority]
  /// is not finite, when a callback could never fire: [onTap] without
  /// [consumeTapEvents], [onDragStart] or [onDragEnd] without [isDraggable],
  /// [onCalloutTap] without [calloutConsumesTapEvents] or without callout text,
  /// when [consumeTapEvents] and [isDraggable] are both set, or when an
  /// annotation that isn't [isEnabled] has [consumeTapEvents], [isDraggable] or
  /// [calloutConsumesTapEvents] set.
  this {
    checkInRange(alpha, 0, 1, 'alpha');
    if (!anchorPoint.isFinite) {
      throw ArgumentError.value(anchorPoint, 'anchorPoint', 'must be finite');
    }
    checkFinite(zPriority, 'zPriority');
    if (displayPriority case final priority?) {
      checkInRange(priority, 0, 1000, 'displayPriority');
    }
    checkTapCallback(onTap, consumeTapEvents: consumeTapEvents);
    if (consumeTapEvents && isDraggable) {
      throw ArgumentError.value(
        isDraggable,
        'isDraggable',
        'requires consumeTapEvents: false, because MapKit drags only a '
            "selected annotation, and a tap doesn't select this one",
      );
    }
    if (!isEnabled) {
      _checkTakesNoTouches(consumeTapEvents, 'consumeTapEvents');
      _checkTakesNoTouches(isDraggable, 'isDraggable');
      _checkTakesNoTouches(
        calloutConsumesTapEvents,
        'calloutConsumesTapEvents',
      );
    }
    if (onCalloutTap != null && !calloutConsumesTapEvents) {
      throw ArgumentError.value(
        onCalloutTap,
        'onCalloutTap',
        'requires calloutConsumesTapEvents: true',
      );
    }
    if (onCalloutTap != null && !_hasCalloutText(title, subtitle)) {
      throw ArgumentError.value(
        onCalloutTap,
        'onCalloutTap',
        'requires a title or subtitle: without text MapKit shows no callout',
      );
    }
    if (onDragStart != null && !isDraggable) {
      throw ArgumentError.value(
        onDragStart,
        'onDragStart',
        'requires isDraggable: true',
      );
    }
    if (onDragEnd != null && !isDraggable) {
      throw ArgumentError.value(
        onDragEnd,
        'onDragEnd',
        'requires isDraggable: true',
      );
    }
  }

  /// Returns a copy with the given fields replaced.
  MKPointAnnotation copyWith({
    CLLocationCoordinate2D? coordinate,
    MKAnnotationIcon? icon,
    String? title = keepString,
    String? subtitle = keepString,
    String? accessibilityLabel = keepString,
    double? alpha,
    Offset? anchorPoint,
    bool? isDraggable,
    bool? isHidden,
    double? zPriority,
    double? displayPriority = keepDouble,
    MKAnnotationViewCollisionMode? collisionMode,
    String? clusteringIdentifier = keepString,
    bool? isEnabled,
    bool? consumeTapEvents,
    VoidCallback? onTap = keepCallback,
    bool? calloutConsumesTapEvents,
    VoidCallback? onCalloutTap = keepCallback,
    ValueChanged<CLLocationCoordinate2D>? onDragStart = keepCoordinateCallback,
    ValueChanged<CLLocationCoordinate2D>? onDragEnd = keepCoordinateCallback,
    VoidCallback? onSelect = keepCallback,
    VoidCallback? onDeselect = keepCallback,
  }) => .new(
    id: id,
    coordinate: coordinate ?? this.coordinate,
    icon: icon ?? this.icon,
    title: identical(title, keepString) ? this.title : title,
    subtitle: identical(subtitle, keepString) ? this.subtitle : subtitle,
    accessibilityLabel: identical(accessibilityLabel, keepString)
        ? this.accessibilityLabel
        : accessibilityLabel,
    alpha: alpha ?? this.alpha,
    anchorPoint: anchorPoint ?? this.anchorPoint,
    isDraggable: isDraggable ?? this.isDraggable,
    isHidden: isHidden ?? this.isHidden,
    zPriority: zPriority ?? this.zPriority,
    displayPriority: identical(displayPriority, keepDouble)
        ? this.displayPriority
        : displayPriority,
    collisionMode: collisionMode ?? this.collisionMode,
    clusteringIdentifier: identical(clusteringIdentifier, keepString)
        ? this.clusteringIdentifier
        : clusteringIdentifier,
    isEnabled: isEnabled ?? this.isEnabled,
    consumeTapEvents: consumeTapEvents ?? this.consumeTapEvents,
    onTap: identical(onTap, keepCallback) ? this.onTap : onTap,
    calloutConsumesTapEvents:
        calloutConsumesTapEvents ?? this.calloutConsumesTapEvents,
    onCalloutTap: identical(onCalloutTap, keepCallback)
        ? this.onCalloutTap
        : onCalloutTap,
    onDragStart: identical(onDragStart, keepCoordinateCallback)
        ? this.onDragStart
        : onDragStart,
    onDragEnd: identical(onDragEnd, keepCoordinateCallback)
        ? this.onDragEnd
        : onDragEnd,
    onSelect: identical(onSelect, keepCallback) ? this.onSelect : onSelect,
    onDeselect: identical(onDeselect, keepCallback)
        ? this.onDeselect
        : onDeselect,
  );

  @override
  bool operator ==(Object other) =>
      other is MKPointAnnotation &&
      other.id == id &&
      other.coordinate == coordinate &&
      other.icon == icon &&
      other.title == title &&
      other.subtitle == subtitle &&
      other.accessibilityLabel == accessibilityLabel &&
      other.alpha == alpha &&
      other.anchorPoint == anchorPoint &&
      other.isDraggable == isDraggable &&
      other.isHidden == isHidden &&
      other.zPriority == zPriority &&
      other.displayPriority == displayPriority &&
      other.collisionMode == collisionMode &&
      other.clusteringIdentifier == clusteringIdentifier &&
      other.isEnabled == isEnabled &&
      other.consumeTapEvents == consumeTapEvents &&
      other.calloutConsumesTapEvents == calloutConsumesTapEvents;

  @override
  int get hashCode => Object.hash(
    id,
    coordinate,
    icon,
    title,
    subtitle,
    accessibilityLabel,
    alpha,
    anchorPoint,
    isDraggable,
    isHidden,
    zPriority,
    displayPriority,
    collisionMode,
    clusteringIdentifier,
    isEnabled,
    consumeTapEvents,
    calloutConsumesTapEvents,
  );

  @override
  String toString() {
    final b = StringBuffer('MKPointAnnotation(')
      ..write('id: ${id.value}, ')
      ..write('coordinate: $coordinate, ')
      ..write('title: $title, ')
      ..write('isHidden: $isHidden, ')
      ..write('isDraggable: $isDraggable, ')
      ..write('isEnabled: $isEnabled, ')
      ..write('onTap: ${onTap != null ? 'set' : 'null'}, ')
      ..write('onSelect: ${onSelect != null ? 'set' : 'null'}');
    return (b..write(')')).toString();
  }
}

void _checkTakesNoTouches(bool flag, String name) {
  if (flag) throw ArgumentError.value(flag, name, 'requires isEnabled: true');
}

final _onlyNewlines = RegExp(r'^[\r\n\u000B\u000C\u0085\u2028\u2029]*$');

bool _hasCalloutText(String? title, String? subtitle) =>
    (title != null && title.isNotEmpty) ||
    (subtitle != null && !_onlyNewlines.hasMatch(subtitle));

/// Pigeon wire conversion for [MKPointAnnotation]; hidden from the barrel.
extension MKPointAnnotationWire on MKPointAnnotation {
  /// Converts this annotation to its Pigeon wire representation.
  PlatformAnnotation toPlatform() => .new(
    id: id.value,
    coordinate: coordinate.toPlatform(),
    icon: icon.toPlatform(),
    title: title,
    subtitle: subtitle,
    calloutConsumesTapEvents: calloutConsumesTapEvents,
    consumeTapEvents: consumeTapEvents,
    isEnabled: isEnabled,
    alpha: alpha,
    anchorPointX: anchorPoint.dx,
    anchorPointY: anchorPoint.dy,
    isDraggable: isDraggable,
    isHidden: isHidden,
    zPriority: zPriority,
    clusteringIdentifier: clusteringIdentifier,
    collisionMode: collisionMode,
    displayPriority: displayPriority,
    spokenLabel: accessibilityLabel,
  );
}
