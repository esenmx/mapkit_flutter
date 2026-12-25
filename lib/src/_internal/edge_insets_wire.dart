import 'package:flutter/painting.dart' show EdgeInsets;
import 'package:mapkit_flutter/src/messages.g.dart';
import 'package:meta/meta.dart';

/// Pigeon wire conversion for [EdgeInsets].
@internal
extension EdgeInsetsWire on EdgeInsets {
  /// Converts these insets to their Pigeon wire representation.
  PlatformEdgeInsets toPlatform() =>
      .new(top: top, left: left, bottom: bottom, right: right);
}
