import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mapkit_flutter/mapkit_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// Regression test for https://github.com/esenmx/mapkit_flutter/issues/34: a
/// controller call made in a map callback waited for the app's next event.
/// Any such event hides the stall, so nothing may pump, print or start a timer
/// while the test waits, and the binding must not draw frames of its own.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('calls made in a callback run at once', (tester) async {
    final applePark = CLLocationCoordinate2D(
      latitude: 37.334922,
      longitude: -122.009033,
    );
    const id = MKAnnotationId('pin');
    final sinceSelect = Stopwatch();
    Duration? moveStarted;
    Duration? regionRead;
    MKMapViewController? controller;

    Future<void> zoomOut() async {
      sinceSelect.start();
      await controller?.setRegion(
        .new(
          center: applePark,
          span: .new(latitudeDelta: 1, longitudeDelta: 1),
        ),
      );
      await controller?.region;
      regionRead = sinceSelect.elapsed;
    }

    await tester.pumpWidget(
      MaterialApp(
        home: MKMapView(
          initialCamera: .new(centerCoordinate: applePark, distance: 1500),
          annotations: {.new(id: id, coordinate: applePark, onSelect: zoomOut)},
          onMapCreated: (c) => controller = c,
          onCameraMoveStarted: () {
            if (sinceSelect.isRunning) moveStarted ??= sinceSelect.elapsed;
          },
        ),
      ),
    );
    final deadline = DateTime.now().add(const .new(seconds: 15));
    while (controller == null && DateTime.now().isBefore(deadline)) {
      await tester.pump(const .new(milliseconds: 100));
    }
    await tester.pump(const .new(seconds: 1));

    final framePolicy = binding.framePolicy;
    addTearDown(() => binding.framePolicy = framePolicy);
    binding.framePolicy = .benchmark;
    await Future<void>.delayed(const .new(seconds: 1));

    check(await controller?.selectAnnotation(id)).equals(true);
    await Future<void>.delayed(const .new(seconds: 3));

    check(
      moveStarted,
      because: 'setRegion must reach MapKit without another event',
    ).isNotNull().isLessThan(const .new(seconds: 1));
    check(
      regionRead,
      because: 'the code after an await must run without another event',
    ).isNotNull().isLessThan(const .new(seconds: 1));
  });
}
