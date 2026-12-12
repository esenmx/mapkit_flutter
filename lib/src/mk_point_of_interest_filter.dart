import 'package:flutter/foundation.dart';
import 'package:mapkit_flutter/src/messages.g.dart';
import 'package:mapkit_flutter/src/mk_enums.dart';

/// Which points of interest (shops, transit, parks…) the base map labels,
/// mirroring `MKPointOfInterestFilter`: [includingAll], [excludingAll],
/// [MKPointOfInterestFilter.including], or [MKPointOfInterestFilter.excluding].
/// See: https://developer.apple.com/documentation/mapkit/mkpointofinterestfilter
@immutable
sealed class const MKPointOfInterestFilter() {
  /// Shows only the listed [categories].
  factory including(List<MKPointOfInterestCategory> categories) =
      IncludingPointsOfInterest;

  /// Shows every category except the listed [categories].
  factory excluding(List<MKPointOfInterestCategory> categories) =
      ExcludingPointsOfInterest;

  /// Shows every point-of-interest category.
  static const MKPointOfInterestFilter includingAll =
      IncludingAllPointsOfInterest();

  /// Hides all points of interest.
  static const MKPointOfInterestFilter excludingAll =
      ExcludingAllPointsOfInterest();
}

/// Shows every point-of-interest category
/// ([MKPointOfInterestFilter.includingAll]).
final class const IncludingAllPointsOfInterest()
    extends MKPointOfInterestFilter {
  /// Creates a filter that includes every point-of-interest category.
  this;

  @override
  bool operator ==(Object other) => other is IncludingAllPointsOfInterest;

  @override
  int get hashCode => 0;

  @override
  String toString() => 'MKPointOfInterestFilter.includingAll';
}

/// Hides all points of interest ([MKPointOfInterestFilter.excludingAll]).
final class const ExcludingAllPointsOfInterest()
    extends MKPointOfInterestFilter {
  /// Creates a filter that excludes every point-of-interest category.
  this;

  @override
  bool operator ==(Object other) => other is ExcludingAllPointsOfInterest;

  @override
  int get hashCode => 1;

  @override
  String toString() => 'MKPointOfInterestFilter.excludingAll';
}

/// Shows only the listed [categories].
// TODO(P3): drop once the lint skips non-const field initializers.
// ignore: prefer_const_constructors_in_immutables
final class IncludingPointsOfInterest(
  List<MKPointOfInterestCategory> categories,
) extends MKPointOfInterestFilter {
  /// Creates a filter that includes only [categories].
  this;

  /// Categories included by this filter.
  final List<MKPointOfInterestCategory> categories = .unmodifiableOf(
    categories,
  );

  @override
  bool operator ==(Object other) =>
      other is IncludingPointsOfInterest &&
      listEquals(other.categories, categories);

  @override
  int get hashCode => Object.hash('including', .hashAll(categories));

  @override
  String toString() => 'MKPointOfInterestFilter.including($categories)';
}

/// Shows every category except the listed [categories].
// TODO(P3): drop once the lint skips non-const field initializers.
// ignore: prefer_const_constructors_in_immutables
final class ExcludingPointsOfInterest(
  List<MKPointOfInterestCategory> categories,
) extends MKPointOfInterestFilter {
  /// Creates a filter that excludes [categories].
  this;

  /// Categories excluded by this filter.
  final List<MKPointOfInterestCategory> categories = .unmodifiableOf(
    categories,
  );

  @override
  bool operator ==(Object other) =>
      other is ExcludingPointsOfInterest &&
      listEquals(other.categories, categories);

  @override
  int get hashCode => Object.hash('excluding', .hashAll(categories));

  @override
  String toString() => 'MKPointOfInterestFilter.excluding($categories)';
}

/// Pigeon wire conversion for [MKPointOfInterestFilter]; hidden from the
/// barrel.
extension MKPointOfInterestFilterWire on MKPointOfInterestFilter {
  /// Converts this filter to its Pigeon wire representation.
  PlatformPointOfInterestFilter toPlatform() => switch (this) {
    IncludingAllPointsOfInterest() => .new(mode: .all, categories: const []),
    ExcludingAllPointsOfInterest() => .new(mode: .none, categories: const []),
    IncludingPointsOfInterest(:final categories) => .new(
      mode: .including,
      categories: categories,
    ),
    ExcludingPointsOfInterest(:final categories) => .new(
      mode: .excluding,
      categories: categories,
    ),
  };
}
