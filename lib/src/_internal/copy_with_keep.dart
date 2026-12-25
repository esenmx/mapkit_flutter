/// `copyWith` defaults meaning "argument omitted".
///
/// Each nullable `copyWith` parameter keeps its real type and defaults to the
/// sentinel of that type; `identical(x, keepX)` tells an omitted argument
/// (keep the field) from an explicit `null` (clear it). Tear-offs and const
/// literals are canonical: to collide, a caller would have to write this exact
/// const literal (or tear off one of these internal functions). Doubles are
/// identical by value, so theirs is one nobody writes or computes.
library;

import 'package:mapkit_flutter/src/cl_location_coordinate_2d.dart';
import 'package:meta/meta.dart';

/// Sentinel for `String?` parameters.
@internal
const String keepString = '\u0000mapkit_flutter.keep';

/// Sentinel for `double?` parameters.
@internal
const double keepDouble = -7.236184950173e-211;

/// Sentinel for `List<double>?` parameters.
@internal
const List<double> keepDoubles = [-1];

/// Sentinel for `VoidCallback?` parameters.
@internal
void keepCallback() {}

/// Sentinel for `ValueChanged<CLLocationCoordinate2D>?` parameters.
@internal
void keepCoordinateCallback(CLLocationCoordinate2D _) {}
