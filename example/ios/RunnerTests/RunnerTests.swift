import Flutter
import MapKit
import UIKit
import UIKit.UIGestureRecognizerSubclass
import XCTest
@testable import mapkit_flutter

private func annotation(_ id: String, callout: Bool = false) -> PlatformAnnotation {
    PlatformAnnotation(
        id: id,
        coordinate: PlatformCoordinate(latitude: 1, longitude: 2),
        icon: PlatformAnnotationIcon(type: .marker),
        calloutConsumesTapEvents: callout,
        consumeTapEvents: false,
        isEnabled: true,
        alpha: 1,
        anchorPointX: 0.5,
        anchorPointY: 1,
        isDraggable: true,
        isHidden: false,
        zPriority: 500,
        collisionMode: .automatic
    )
}

@MainActor
final class RunnerTests: XCTestCase {
    func testEvChargerMapsOnEveryOS() {
        XCTAssertEqual(PlatformPointOfInterestCategory.evCharger.mkCategory, .evCharger)
    }

    func testCalloutRecognizerAddedOncePerView() throws {
        let host = MapKitViewHost(registrar: NoopMessenger(), id: 0)
        try host.updateAnnotations(toAdd: [annotation("a", callout: true)], toChange: [], idsToRemove: [])
        let view = MKMarkerAnnotationView(annotation: host.annotationsById["a"], reuseIdentifier: nil)

        host.mapView(host.mapView, didSelect: view)
        host.mapView(host.mapView, didSelect: view)

        let recognizers = (view.gestureRecognizers ?? []).filter { $0 is InfoWindowTapGestureRecognizer }
        XCTAssertEqual(recognizers.count, 1)
    }

    func testMapFeaturePayloadMapsTypeAndCategory() {
        let payload = PlatformMapFeature.make(
            featureType: .territory,
            coordinate: CLLocationCoordinate2D(latitude: 37.32, longitude: -122.03),
            title: "Cupertino",
            category: .evCharger)

        XCTAssertEqual(payload.featureType, .territory)
        XCTAssertEqual(payload.coordinate.latitude, 37.32)
        XCTAssertEqual(payload.coordinate.longitude, -122.03)
        XCTAssertEqual(payload.title, "Cupertino")
        XCTAssertEqual(payload.pointOfInterestCategory, .evCharger)
    }

    func testIOS18CategoryDroppedBeforeIOS18() {
        if #available(iOS 18.0, *) {
            XCTAssertEqual(PlatformPointOfInterestCategory.golf.mkCategory, .golf)
        } else {
            XCTAssertNil(PlatformPointOfInterestCategory.golf.mkCategory)
        }
    }

    /// Run on an iOS 17 simulator to exercise the throw: a filter naming an
    /// iOS 18 category fails instead of silently becoming `including([])`,
    /// which would hide every point of interest.
    func testIOS18CategoryInAFilterFailsBeforeIOS18() throws {
        let filter = PlatformPointOfInterestFilter(mode: .including, categories: [.golf, .cafe])
        if #available(iOS 18.0, *) {
            XCTAssertNotNil(try FlutterMapView.poiFilter(from: filter))
        } else {
            XCTAssertThrowsError(try FlutterMapView.poiFilter(from: filter)) { error in
                XCTAssertEqual((error as? MapKitHostError)?.code, "unavailable-poi-category")
            }
        }
    }

    func testCalloutRecognizerRemovedWhenCalloutDisabled() throws {
        let host = MapKitViewHost(registrar: NoopMessenger(), id: 0)
        try host.updateAnnotations(toAdd: [annotation("a", callout: true)], toChange: [], idsToRemove: [])
        let view = MKMarkerAnnotationView(annotation: host.annotationsById["a"], reuseIdentifier: nil)

        host.mapView(host.mapView, didSelect: view)
        XCTAssertEqual((view.gestureRecognizers ?? []).filter { $0 is InfoWindowTapGestureRecognizer }.count, 1)

        if let flutterAnnotation = host.annotationsById["a"] {
            flutterAnnotation.calloutConsumesTapEvents = false
            host.syncCalloutTapGestureRecognizer(for: flutterAnnotation, on: view)
        }
        XCTAssertEqual((view.gestureRecognizers ?? []).filter { $0 is InfoWindowTapGestureRecognizer }.count, 0)
    }

    func testLayoutMarginsAppliesAndRestoresDefaultWhenCleared() throws {
        let mapView = FlutterMapView()
        let initialMargins = mapView.layoutMargins

        func config(layoutMargins: PlatformEdgeInsets? = nil) -> PlatformMapConfiguration {
            PlatformMapConfiguration(
                kind: .standard, emphasisStyle: .standard, elevationStyle: .flat, showsTraffic: false,
                showsCompass: true, showsScale: false, showsUserLocation: false, showsUserTrackingButton: false,
                userTrackingMode: .none, insetsLayoutMarginsFromSafeArea: true, isRotateEnabled: true,
                isScrollEnabled: true, isZoomEnabled: true, isPitchEnabled: true, clusterConsumesTapEvents: false,
                selectableMapFeatures: [],
                layoutMargins: layoutMargins)
        }

        try mapView.apply(configuration: config())
        XCTAssertEqual(mapView.layoutMargins, initialMargins)

        try mapView.apply(configuration: config(
            layoutMargins: PlatformEdgeInsets(top: 10, left: 20, bottom: 240, right: 30)))
        XCTAssertEqual(mapView.layoutMargins, UIEdgeInsets(top: 10, left: 20, bottom: 240, right: 30))

        try mapView.apply(configuration: config(
            layoutMargins: PlatformEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)))
        XCTAssertEqual(mapView.layoutMargins, .zero)

        try mapView.apply(configuration: config())
        XCTAssertEqual(mapView.layoutMargins, initialMargins)
    }
}

/// A tap recognizer pinned to one location, so tap routing runs without touches.
final class FixedPointTap: UITapGestureRecognizer {
    private let point: CGPoint

    init(at point: CGPoint) {
        self.point = point
        super.init(target: nil, action: nil)
    }

    override func location(in view: UIView?) -> CGPoint { point }
}

@MainActor
final class CameraAndTapTests: XCTestCase {
    func testCameraMoveBeforeFirstLayoutSurvivesIt() throws {
        let host = MapKitViewHost(registrar: NoopMessenger(), id: 0)
        try host.initialize(params: PlatformMapViewCreationParams(
            initialCamera: PlatformMapCamera(
                centerCoordinate: PlatformCoordinate(latitude: 10, longitude: 10), distance: 500_000, heading: 0, pitch: 0),
            configuration: PlatformMapConfiguration(
                kind: .standard, emphasisStyle: .standard, elevationStyle: .flat, showsTraffic: false,
                showsCompass: true, showsScale: false, showsUserLocation: false, showsUserTrackingButton: false,
                userTrackingMode: .none, insetsLayoutMarginsFromSafeArea: true, isRotateEnabled: true,
                isScrollEnabled: true, isZoomEnabled: true, isPitchEnabled: true, clusterConsumesTapEvents: false,
                selectableMapFeatures: []),
            annotations: [], polylines: [], polygons: [], circles: []))
        try host.setCamera(
            camera: PlatformMapCamera(
                centerCoordinate: PlatformCoordinate(latitude: 40, longitude: 20), distance: 50_000, heading: 0, pitch: 0),
            animated: true)

        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        host.mapView.layoutIfNeeded()

        let center = try XCTUnwrap(try host.getCamera()).centerCoordinate
        XCTAssertEqual(center.latitude, 40, accuracy: 0.01)
        XCTAssertEqual(center.longitude, 20, accuracy: 0.01)
    }

    func testTapOnAnAnnotationViewIsNotAMapTap() async throws {
        let messenger = NoopMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        let pin = MKAnnotationView(annotation: try FlutterAnnotation(fromPlatform: annotation("a")), reuseIdentifier: nil)
        pin.frame = CGRect(x: 100, y: 100, width: 40, height: 40)
        host.mapView.addSubview(pin)

        TouchHandler.handleMapTaps(tap: FixedPointTap(at: CGPoint(x: 120, y: 120)), flutterApi: host.flutterApi, in: host.mapView)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(messenger.sent("onMapTap"), 0)

        TouchHandler.handleMapTaps(tap: FixedPointTap(at: CGPoint(x: 300, y: 300)), flutterApi: host.flutterApi, in: host.mapView)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(messenger.sent("onMapTap"), 1)
    }

    func testATapOnADisabledPinIsAMapTap() async throws {
        let messenger = NoopMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        let disabled = try FlutterAnnotation(fromPlatform: titledAnnotation("a", enabled: false))
        let pin = MKAnnotationView(annotation: disabled, reuseIdentifier: nil)
        pin.frame = CGRect(x: 100, y: 100, width: 40, height: 40)
        host.mapView.addSubview(pin)

        TouchHandler.handleMapTaps(
            tap: FixedPointTap(at: CGPoint(x: 120, y: 120)), flutterApi: host.flutterApi, in: host.mapView)
        try await Task.sleep(for: .milliseconds(300))

        XCTAssertEqual(messenger.sent("onMapTap"), 1)
    }

    /// A finger at `point`, in the coordinates of `map`, on `touched`.
    private final class Finger: UITouch {
        let map: UIView, point: CGPoint, touched: UIView
        var now = Phase.began
        init(at point: CGPoint, in map: UIView, on touched: UIView) {
            (self.map, self.point, self.touched) = (map, point, touched)
        }
        override var view: UIView? { touched }
        override var phase: Phase { now }
        override func location(in view: UIView?) -> CGPoint { map.convert(point, to: view) }
    }

    /// An event with every finger a recognizer has, also one that lifts in it.
    private final class Touches: UIEvent {
        let fingers: Set<UITouch>
        init(_ fingers: Set<UITouch>) { self.fingers = fingers }
        override func touches(for gesture: UIGestureRecognizer) -> Set<UITouch>? { fingers }
    }

    /// Whether the map's one tap recognizer takes a touch; if so, it fires as the
    /// finger lifts, at `end` if that is elsewhere.
    private func tap(
        _ host: MapKitViewHost, at point: CGPoint, on touched: UIView, liftedAt end: CGPoint? = nil,
        takenBy other: UIGestureRecognizer? = nil
    ) throws -> Bool {
        let recognizers = (host.mapView.gestureRecognizers ?? []).compactMap { $0 as? AnnotationTapGestureRecognizer }
        XCTAssertEqual(recognizers.count, 1)
        let recognizer = try XCTUnwrap(recognizers.first)
        let finger = Finger(at: point, in: host.mapView, on: touched)
        guard recognizer.gestureRecognizer(recognizer, shouldReceive: finger) else { return false }
        if let other { XCTAssertFalse(recognizer.canBePrevented(by: other)) }
        // Called by hand below: a recognizer fires, and is ready again, only later.
        recognizer.removeTarget(nil, action: nil)
        recognizer.touchesEnded([Finger(at: end ?? point, in: host.mapView, on: touched)], with: UIEvent())
        host.onAnnotationTapped(recognizer)
        return true
    }

    /// Each view 40 points wide, at `points`, in this order.
    private func place(_ views: [MKAnnotationView], at points: [CGPoint], in host: MapKitViewHost) {
        for (view, point) in zip(views, points) {
            host.mapView.addSubview(view)
            view.frame = CGRect(x: point.x - 20, y: point.y - 20, width: 40, height: 40)
        }
    }

    func testATapOnAConsumingPinOrClusterIsReportedOnce() async throws {
        let messenger = NoopMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        try host.updateMapConfiguration(configuration: mapConfiguration(clustersConsumeTaps: true))
        try host.updateAnnotations(
            toAdd: [titledAnnotation("tap", consumesTaps: true), titledAnnotation("plain")], toChange: [], idsToRemove: [])
        let pin = host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById["tap"]))
        let plain = host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById["plain"]))
        let cluster = try XCTUnwrap(host.mapView(
            host.mapView, viewFor: MKClusterAnnotation(memberAnnotations: Array(host.annotationsById.values))))
        place([pin, plain, cluster], at: [.init(x: 50, y: 100), .init(x: 150, y: 100), .init(x: 250, y: 100)], in: host)

        XCTAssertTrue(try tap(host, at: pin.center, on: pin))
        XCTAssertTrue(try tap(host, at: cluster.center, on: cluster))
        XCTAssertFalse(try tap(host, at: plain.center, on: plain))
        XCTAssertFalse(try tap(host, at: CGPoint(x: 350, y: 300), on: host.mapView))

        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(messenger.sent("onAnnotationTap"), 1)
        XCTAssertEqual(messenger.sent("onClusterTap"), 1)
    }

    /// The map pans under a finger that moves, unless panning is off.
    func testAFingerThatSlidesOffAConsumingPinIsNoTap() async throws {
        let messenger = NoopMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        try host.updateAnnotations(
            toAdd: [titledAnnotation("a", icon: pngIcon(width: 40, height: 40), consumesTaps: true)],
            toChange: [], idsToRemove: [])
        let pin = host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById["a"]))
        place([pin], at: [CGPoint(x: 100, y: 100)], in: host)

        // The pin covers 80 to 120.
        for (landing, end, taps) in [(85, 118, 1), (118, 126, 2), (118, 160, 2)] {
            XCTAssertTrue(try tap(host, at: CGPoint(x: landing, y: 100), on: pin, liftedAt: CGPoint(x: end, y: 100)))
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertEqual(messenger.sent("onAnnotationTap"), taps, "from \(landing) to \(end)")
        }
    }

    func testATouchTheMapTakesForAPanOrPinchIsNoTap() async throws {
        let messenger = NoopMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        try host.updateAnnotations(toAdd: [titledAnnotation("a", consumesTaps: true)], toChange: [], idsToRemove: [])
        let pin = host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById["a"]))
        place([pin], at: [CGPoint(x: 100, y: 100)], in: host)

        XCTAssertTrue(try tap(host, at: pin.center, on: pin, takenBy: UIPanGestureRecognizer()))
        XCTAssertTrue(try tap(host, at: pin.center, on: pin, takenBy: UIPinchGestureRecognizer()))
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(messenger.sent("onAnnotationTap"), 0)

        XCTAssertTrue(try tap(host, at: pin.center, on: pin))
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(messenger.sent("onAnnotationTap"), 1, "the next tap counts")
    }

    /// MapKit's press waits for this recognizer: if it fails, that press selects the
    /// pin under the first finger, and the open callout of another one closes.
    func testTwoFingersOnConsumingPinsAreNoTapAndDecideNothingUntilBothAreUp() async throws {
        let messenger = NoopMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        let icon = pngIcon(width: 40, height: 40)
        try host.updateAnnotations(
            toAdd: ["a", "b"].map { titledAnnotation($0, icon: icon, consumesTaps: true) }, toChange: [], idsToRemove: [])
        let pins = try ["a", "b"].map {
            host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById[$0]))
        }
        let points = [CGPoint(x: 100, y: 100), CGPoint(x: 300, y: 100)]
        place(pins, at: points, in: host)
        let recognizer = try XCTUnwrap(
            (host.mapView.gestureRecognizers ?? []).compactMap { $0 as? AnnotationTapGestureRecognizer }.first)
        // Called by hand below, as in `tap`.
        recognizer.removeTarget(nil, action: nil)
        // Counted, because `state` reads `.possible` again right after `.failed`.
        var decisions = 0
        let observation = recognizer.observe(\.state) { _, _ in decisions += 1 }
        defer { observation.invalidate() }

        for (name, firstUp) in [("lifted", .ended), ("cancelled", .cancelled)] as [(String, UITouch.Phase)] {
            decisions = 0
            let fingers = zip(points, pins).map { Finger(at: $0, in: host.mapView, on: $1) }
            for (index, finger) in fingers.enumerated() {
                XCTAssertTrue(recognizer.gestureRecognizer(recognizer, shouldReceive: finger))
                recognizer.touchesBegan([finger], with: Touches(Set(fingers.prefix(index + 1))))
                XCTAssertEqual(decisions, 0, "\(index + 1) down, before one is \(name)")
            }
            fingers[0].now = firstUp
            if firstUp == .cancelled {
                recognizer.touchesCancelled([fingers[0]], with: Touches(Set(fingers)))
            } else {
                recognizer.touchesEnded([fingers[0]], with: Touches(Set(fingers)))
            }
            XCTAssertEqual(decisions, 0, "one \(name), one still down")
            fingers[1].now = .ended
            recognizer.touchesEnded([fingers[1]], with: Touches([fingers[1]]))
            XCTAssertEqual(decisions, 1, "one \(name), then the other lifted")
            XCTAssertEqual(recognizer.state, .recognized, "one \(name), then the other lifted")
            host.onAnnotationTapped(recognizer)
            try await Task.sleep(for: .milliseconds(200))
            XCTAssertEqual(messenger.sent("onAnnotationTap"), 0, "one \(name), then the other lifted")
        }

        decisions = 0
        let only = Finger(at: points[0], in: host.mapView, on: pins[0])
        XCTAssertTrue(recognizer.gestureRecognizer(recognizer, shouldReceive: only))
        recognizer.touchesBegan([only], with: Touches([only]))
        only.now = .cancelled
        recognizer.touchesCancelled([only], with: Touches([only]))
        XCTAssertEqual(decisions, 1, "MapKit's recognizers wait until this one has decided")

        XCTAssertTrue(try tap(host, at: points[0], on: pins[0]))
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(messenger.sent("onAnnotationTap"), 1, "the next tap counts")
    }

    /// A press that has begun blocks every recognizer that no delegate lets run beside it.
    func testTheMapCanMoveAfterItsLongPressButNoTapFollows() throws {
        let map = FlutterMapView()
        // MapKit's own press sits on a view inside the map.
        let presses = (map.gestureRecognizers ?? []).filter { $0 is UILongPressGestureRecognizer }
        XCTAssertEqual(presses.count, 1)
        let press = try XCTUnwrap(presses.first)
        func runsBeside(_ other: UIGestureRecognizer) -> Bool {
            press.delegate?.gestureRecognizer?(press, shouldRecognizeSimultaneouslyWith: other) ?? false
        }

        XCTAssertTrue(runsBeside(UIPanGestureRecognizer()))
        XCTAssertTrue(runsBeside(UIPinchGestureRecognizer()))
        XCTAssertTrue(runsBeside(UIRotationGestureRecognizer()))
        XCTAssertTrue(runsBeside(UILongPressGestureRecognizer()), "MapKit's press on a pin begins first")
        XCTAssertFalse(runsBeside(UITapGestureRecognizer()))
    }

    /// MapKit selects a pin with a press, and drags one that was selected before.
    func testMapKitsPressKeepsTheMapStillOnlyWhereItDragsAPin() throws {
        final class Press: UILongPressGestureRecognizer {
            var point = CGPoint.zero
            override func location(in view: UIView?) -> CGPoint { point }
        }
        let host = MapKitViewHost(registrar: NoopMessenger(), id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        let icon = pngIcon(width: 40, height: 40)
        try host.updateAnnotations(
            toAdd: [
                titledAnnotation("plain", icon: icon), titledAnnotation("tap", icon: icon, consumesTaps: true),
                titledAnnotation("drag", icon: icon, draggable: true), titledAnnotation("beside", icon: icon),
            ], toChange: [], idsToRemove: [])
        let pins = try ["plain", "tap", "drag", "beside"].map {
            host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById[$0]))
        }
        let points = [CGPoint(x: 50, y: 100), CGPoint(x: 150, y: 100), CGPoint(x: 250, y: 100)]
        place(pins, at: points, in: host)
        let mapKitsContent = UIView()
        host.mapView.addSubview(mapKitsContent)
        let press = Press()
        mapKitsContent.addGestureRecognizer(press)
        let map: any UIGestureRecognizerDelegate = host.mapView
        func begin(at point: CGPoint) {
            press.point = point
            XCTAssertEqual(map.gestureRecognizerShouldBegin?(press), true)
        }
        func runsBeside(_ other: UIGestureRecognizer) -> Bool? {
            let answer = map.gestureRecognizer?(press, shouldRecognizeSimultaneouslyWith: other)
            XCTAssertEqual(map.gestureRecognizer?(other, shouldRecognizeSimultaneouslyWith: press), answer)
            return answer
        }

        begin(at: points[0])
        XCTAssertEqual(runsBeside(UIPanGestureRecognizer()), true, "plain")
        pins[0].isSelected = true
        begin(at: points[0])
        XCTAssertEqual(runsBeside(UIPanGestureRecognizer()), true, "plain, selected")
        begin(at: points[1])
        XCTAssertEqual(runsBeside(UIPanGestureRecognizer()), true, "consumes taps")
        XCTAssertEqual(runsBeside(UITapGestureRecognizer()), true, "a slow tap beside it")
        begin(at: points[2])
        XCTAssertEqual(runsBeside(UIPanGestureRecognizer()), true, "draggable, not selected")
        pins[2].isSelected = true
        XCTAssertEqual(runsBeside(UIPanGestureRecognizer()), true, "selected by this press")

        // The pin covers 230 to 270.
        for (x, still) in [(250, true), (279, true), (281, false), (221, true), (219, false)] {
            begin(at: CGPoint(x: x, y: 100))
            XCTAssertEqual(runsBeside(UIPanGestureRecognizer()), !still, "pan, pressed at \(x)")
            XCTAssertEqual(runsBeside(UIPinchGestureRecognizer()), !still, "pinch, pressed at \(x)")
            XCTAssertEqual(runsBeside(UILongPressGestureRecognizer()), true, "onLongPress, pressed at \(x)")
        }

        // MapKit takes the pin nearest to the finger: this one covers 275 to 315.
        place([pins[3]], at: [CGPoint(x: 295, y: 100)], in: host)
        for (x, still) in [(278, false), (274, false), (271, true)] {
            begin(at: CGPoint(x: x, y: 100))
            XCTAssertEqual(runsBeside(UIPanGestureRecognizer()), !still, "pan, pressed at \(x) beside a pin")
        }
    }

    func testWhereConsumingPinsOverlapTheTopMostOneIsTapped() async throws {
        let messenger = NoopMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        try host.updateAnnotations(
            toAdd: [
                titledAnnotation("top", consumesTaps: true, zPriority: 1000), titledAnnotation("below", consumesTaps: true),
            ], toChange: [], idsToRemove: [])
        let views = try ["top", "below"].map {
            host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById[$0]))
        }
        let point = CGPoint(x: 100, y: 100)
        place(views, at: [point, point], in: host)

        // UIKit gives the touch to the view added last, here the one below.
        XCTAssertTrue(try tap(host, at: point, on: views[1]))
        try await Task.sleep(for: .milliseconds(200))

        XCTAssertEqual(messenger.args(of: "onAnnotationTap").map { $0.first as? String }, ["top"])
    }

    func testATouchOnACalloutOrControlAboveAConsumingPinIsNotItsTap() throws {
        let host = MapKitViewHost(registrar: NoopMessenger(), id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        try host.updateAnnotations(
            toAdd: [titledAnnotation("below", consumesTaps: true), titledAnnotation("open")], toChange: [], idsToRemove: [])
        let below = host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById["below"]))
        let open = host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById["open"]))
        place([below, open], at: [CGPoint(x: 100, y: 100), CGPoint(x: 100, y: 160)], in: host)
        let callout = UIView(frame: CGRect(x: 0, y: -60, width: 40, height: 60))
        open.addSubview(callout)
        let control = UIView(frame: below.frame)
        host.mapView.addSubview(control)

        XCTAssertFalse(try tap(host, at: below.center, on: callout))
        XCTAssertFalse(try tap(host, at: below.center, on: control))
        XCTAssertTrue(try tap(host, at: below.center, on: host.mapView))
    }

    func testATouchOnThePinsOwnCalloutIsNotItsTap() throws {
        for icon in [pngIcon(), PlatformAnnotationIcon(type: .marker)] {
            let host = MapKitViewHost(registrar: NoopMessenger(), id: 0)
            host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
            try host.updateAnnotations(
                toAdd: [titledAnnotation("a", title: "A", icon: icon, consumesTaps: true)], toChange: [], idsToRemove: [])
            let view = host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById["a"]))
            place([view], at: [CGPoint(x: 100, y: 200)], in: host)
            view.isSelected = true
            let callout = UIView(frame: CGRect(x: -20, y: -60, width: 80, height: 60))
            view.addSubview(callout)

            XCTAssertFalse(try tap(host, at: CGPoint(x: 100, y: 150), on: callout))
            XCTAssertTrue(try tap(host, at: CGPoint(x: 100, y: 200), on: view))
        }
    }

    func testTheWholeBalloonOfASelectedMarkerTakesTaps() async throws {
        let (host, view) = try await shown(
            titledAnnotation("a", title: "A", icon: PlatformAnnotationIcon(type: .marker), consumesTaps: true))
        let middle = { host.mapView.convert(CGPoint(x: view.bounds.midX, y: -20), from: view) }
        XCTAssertFalse(try tap(host, at: middle(), on: host.mapView), "the small balloon ends below")

        XCTAssertTrue(try host.selectAnnotation(annotationId: "a"))
        try await Task.sleep(for: .seconds(1))

        XCTAssertTrue(view.isSelected)
        XCTAssertTrue(try tap(host, at: middle(), on: host.mapView))
        XCTAssertIdentical(TouchHandler.annotationView(at: middle(), in: host.mapView), view, "a map tap otherwise")
    }

    func testMapKitsSelectionWaitsForThePinsTapButTheMapsLongPressDoesNot() throws {
        let host = MapKitViewHost(registrar: NoopMessenger(), id: 0)
        let recognizer = AnnotationTapGestureRecognizer(host: host)
        func waits(_ other: UIGestureRecognizer, on view: UIView) -> Bool {
            view.addGestureRecognizer(other)
            return recognizer.gestureRecognizer(recognizer, shouldBeRequiredToFailBy: other)
        }
        let mapKitsContent = UIView()

        XCTAssertTrue(waits(UITapGestureRecognizer(), on: mapKitsContent))
        XCTAssertTrue(waits(UILongPressGestureRecognizer(), on: mapKitsContent))
        XCTAssertFalse(waits(UILongPressGestureRecognizer(), on: host.mapView))
        XCTAssertFalse(waits(UIPanGestureRecognizer(), on: mapKitsContent))
        XCTAssertFalse(recognizer.canBePrevented(by: UILongPressGestureRecognizer()))
    }

    /// MapKit selects 0.2 seconds into a press and again as the finger moves.
    func testASelectionDuringAPressIsRevertedAndNoTap() async throws {
        final class Press: UILongPressGestureRecognizer {
            var now = State.possible
            override var state: State { get { now } set {} }
        }
        let messenger = NoopMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        try host.updateAnnotations(toAdd: [titledAnnotation("a", consumesTaps: true)], toChange: [], idsToRemove: [])
        let view = host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById["a"]))
        let mapKitsContent = UIView()
        host.mapView.addSubview(mapKitsContent)
        mapKitsContent.addSubview(view)
        let mapKitsPress = Press()
        mapKitsContent.addGestureRecognizer(mapKitsPress)
        let longPress = Press()
        host.mapView.addGestureRecognizer(longPress)

        for (mapKits, own) in [
            (.began, .possible), (.changed, .possible), (.ended, .ended),
        ] as [(UIGestureRecognizer.State, UIGestureRecognizer.State)] {
            mapKitsPress.now = mapKits
            longPress.now = own
            host.mapView(host.mapView, didSelect: view)
        }
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(messenger.sent("onAnnotationTap"), 0)
        XCTAssertEqual(messenger.sent("onAnnotationSelect"), 0)

        // Lifted before the map's long press: a slow tap beside the pin.
        mapKitsPress.now = .ended
        longPress.now = .failed
        host.mapView(host.mapView, didSelect: view)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(messenger.sent("onAnnotationTap"), 1)
    }

    /// `pin` on a map in a window; without one `mapView.view(for:)` is nil.
    private func shown(_ pin: PlatformAnnotation) async throws -> (host: MapKitViewHost, view: MKAnnotationView) {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        addTeardownBlock { @MainActor in window.isHidden = true }
        let host = MapKitViewHost(registrar: NoopMessenger(), id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        window.rootViewController?.view.addSubview(host.mapView)
        host.mapView.setRegion(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1)), animated: false)
        try host.updateAnnotations(toAdd: [pin], toChange: [], idsToRemove: [])
        let annotation = try XCTUnwrap(host.annotationsById[pin.id])
        for _ in 0..<50 {
            if let view = host.mapView.view(for: annotation) { return (host, view) }
            try await Task.sleep(for: .milliseconds(100))
        }
        return (host, try XCTUnwrap(host.mapView.view(for: annotation)))
    }

    func testADisabledPinTakesNoTouchesUntilItIsEnabled() async throws {
        let (host, view) = try await shown(titledAnnotation("a", enabled: false))
        XCTAssertFalse(view.isEnabled)
        XCTAssertFalse(view.isUserInteractionEnabled)

        try host.updateAnnotations(toAdd: [], toChange: [titledAnnotation("a")], idsToRemove: [])

        XCTAssertTrue(view.isEnabled)
        XCTAssertTrue(view.isUserInteractionEnabled)
    }

    /// MapKit opens nothing for a disabled view, whatever `selectedAnnotations` says.
    func testSelectAnnotationOpensADisabledPin() async throws {
        let pin = titledAnnotation("a", title: "A", icon: pngIcon(), enabled: false)
        let (host, view) = try await shown(pin)

        XCTAssertTrue(try host.selectAnnotation(annotationId: "a"))
        try await Task.sleep(for: .milliseconds(200))

        XCTAssertTrue(view.isSelected)
        XCTAssertFalse(view.isEnabled)

        // The same before MapKit has made the view.
        try host.updateAnnotations(toAdd: [pin], toChange: [], idsToRemove: [])
        XCTAssertTrue(try host.selectAnnotation(annotationId: "a"))
        try await Task.sleep(for: .seconds(1))
        let next = try XCTUnwrap(host.mapView.view(for: try XCTUnwrap(host.annotationsById["a"])))
        XCTAssertTrue(next.isSelected)
        XCTAssertFalse(next.isEnabled)
    }

    func testARestyleLeavesAPinHiddenThatCollides() async throws {
        let low = { (alpha: Double) in
            titledAnnotation("low", icon: pngIcon(width: 40), alpha: alpha, displayPriority: 250)
        }
        let (host, view) = try await shown(low(1))
        try host.updateAnnotations(
            toAdd: [titledAnnotation("high", icon: pngIcon(width: 40), displayPriority: 1000)], toChange: [], idsToRemove: [])
        try await Task.sleep(for: .seconds(2))
        XCTAssertTrue(view.isHidden, "MapKit hides the lower priority")

        try host.updateAnnotations(toAdd: [], toChange: [low(0.5)], idsToRemove: [])
        try await Task.sleep(for: .milliseconds(500))

        XCTAssertEqual(view.alpha, 0.5, accuracy: 0.01)
        XCTAssertTrue(view.isHidden)
    }
}

@MainActor
final class LookAroundPresentationTests: XCTestCase {
    func testRejectedPresentationFailsInsteadOfHanging() async throws {
        let offscreen = UIViewController()
        let failed = expectation(description: "fails")

        MapKitViewHost.present(UIViewController(), over: offscreen) { result in
            if case .failure(let error as MapKitHostError) = result, error.code == "look-around-failed" {
                failed.fulfill()
            } else {
                XCTFail("expected look-around-failed, got \(result)")
            }
        }

        await fulfillment(of: [failed], timeout: 3)
    }

    func testAcceptedPresentationSucceedsOnce() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        addTeardownBlock { @MainActor in window.isHidden = true }
        let presented = expectation(description: "presents")
        presented.assertForOverFulfill = true
        let vc = UIViewController()

        MapKitViewHost.present(vc, over: root) { result in
            if case .success(true) = result { presented.fulfill() } else { XCTFail("expected success, got \(result)") }
        }

        await fulfillment(of: [presented], timeout: 3)
        XCTAssertIdentical(root.presentedViewController, vc)
        root.dismiss(animated: false)
    }

    func testPresentationOverAnInFlightPresentationReportsOnce() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        addTeardownBlock { @MainActor in window.isHidden = true }
        var results: [Result<Bool, Error>] = []

        root.present(UIViewController(), animated: true)
        MapKitViewHost.present(UIViewController(), over: root) { results.append($0) }

        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(results.count, 1, "completions: \(results)")
        guard case .success(true) = results.first else {
            return XCTFail("UIKit presented Look Around but the result is \(results)")
        }
        root.dismiss(animated: false)
    }
}

/// A 400×400 pt ocean map at 0°,0° spanning 1°: 400 points per degree.
@MainActor
final class SnapshotDrawOrderTests: XCTestCase {
    private func oceanHost() -> MapKitViewHost {
        let host = MapKitViewHost(registrar: NoopMessenger(), id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        host.mapView.setRegion(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1)), animated: false)
        return host
    }

    private func redIcon() throws -> PlatformAnnotationIcon {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 30, height: 30), format: format).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 30, height: 30))
        }
        return PlatformAnnotationIcon(
            type: .image, imageBytes: [UInt8](try XCTUnwrap(image.pngData())), imagePixelRatio: 1)
    }

    /// RGBA bytes of the snapshot, top row first.
    private func snapshot(_ host: MapKitViewHost) throws -> (bytes: [UInt8], width: Int) {
        let png = Data(try snapshotResult(host, annotations: true).get())
        let image = try XCTUnwrap(UIImage(data: png)?.cgImage)
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let drawn = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(
                data: raw.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        XCTAssertTrue(drawn)
        return (bytes, image.width)
    }

    private func rgb(_ shot: (bytes: [UInt8], width: Int), at coordinate: CLLocationCoordinate2D, in host: MapKitViewHost)
        -> (r: Double, g: Double, b: Double) {
        let point = host.mapView.convert(coordinate, toPointTo: host.mapView)
        let scale = CGFloat(shot.width) / 400
        let i = (Int(point.y * scale) * shot.width + Int(point.x * scale)) * 4
        return (Double(shot.bytes[i]) / 255, Double(shot.bytes[i + 1]) / 255, Double(shot.bytes[i + 2]) / 255)
    }

    func testSnapshotDrawsAnnotationsAboveOverlays() throws {
        let host = oceanHost()
        try host.updatePolygons(toAdd: [PlatformPolygon(
            id: "square",
            coordinates: [
                PlatformCoordinate(latitude: -0.1, longitude: 0.1), PlatformCoordinate(latitude: -0.1, longitude: 0.3),
                PlatformCoordinate(latitude: -0.3, longitude: 0.3), PlatformCoordinate(latitude: -0.3, longitude: 0.1),
            ],
            interiorPolygons: [], fillColorArgb: 0xFF00_FF00, strokeColorArgb: 0xFF00_FF00, lineWidth: 1,
            zIndex: 0, isHidden: false, consumeTapEvents: false, level: .aboveRoads)], toChange: [], idsToRemove: [])
        try host.updateAnnotations(toAdd: [PlatformAnnotation(
            id: "inside", coordinate: PlatformCoordinate(latitude: -0.2, longitude: 0.2), icon: try redIcon(),
            calloutConsumesTapEvents: false, consumeTapEvents: false, isEnabled: true,
            alpha: 1, anchorPointX: 0.5, anchorPointY: 0.5, isDraggable: false,
            isHidden: false, zPriority: 500, collisionMode: .automatic)], toChange: [], idsToRemove: [])

        let shot = try snapshot(host)

        let pin = rgb(shot, at: CLLocationCoordinate2D(latitude: -0.2, longitude: 0.2), in: host)
        let polygon = rgb(shot, at: CLLocationCoordinate2D(latitude: -0.12, longitude: 0.12), in: host)
        XCTAssertTrue(pin.r > 0.8 && pin.g < 0.3 && pin.b < 0.3, "pin inside the polygon is drawn under it: \(pin)")
        XCTAssertTrue(polygon.g > 0.8 && polygon.r < 0.3, "polygon pixel is \(polygon)")
    }

    func testSnapshotDrawsGradientPolylinesWithTheirGradient() throws {
        let host = oceanHost()
        try host.updatePolylines(toAdd: [PlatformPolyline(
            id: "route",
            coordinates: [PlatformCoordinate(latitude: 0, longitude: -0.4), PlatformCoordinate(latitude: 0, longitude: 0.4)],
            strokeColorArgb: 0xFF00_FF00, lineWidth: 12, lineCap: .butt, lineJoin: .round, isHidden: false,
            consumeTapEvents: false, isGeodesic: false, level: .aboveRoads, zIndex: 0,
            gradientColorsArgb: [0xFFFF_0000, 0xFF00_00FF])], toChange: [], idsToRemove: [])

        let shot = try snapshot(host)

        let start = rgb(shot, at: CLLocationCoordinate2D(latitude: 0, longitude: -0.38), in: host)
        let end = rgb(shot, at: CLLocationCoordinate2D(latitude: 0, longitude: 0.38), in: host)
        XCTAssertTrue(start.r > 0.8 && start.g < 0.3 && start.b < 0.3, "gradient start is \(start)")
        XCTAssertTrue(end.b > 0.8 && end.r < 0.3 && end.g < 0.3, "gradient end is \(end)")
    }
}

/// A callout tap recognizer pinned to one location, in the annotation view's
/// coordinates.
final class FixedPointCalloutTap: InfoWindowTapGestureRecognizer {
    private let point: CGPoint

    init(at point: CGPoint) {
        self.point = point
        super.init(target: nil, action: nil)
    }

    override func location(in view: UIView?) -> CGPoint { point }
}

@MainActor
final class CalloutTests: XCTestCase {
    /// A map in a real window with annotation "a" selected and its callout up.
    private func mapWithSelectedCallout(
        _ messenger: NoopMessenger, subtitle: String? = "Subtitle",
        icon: PlatformAnnotationIcon = PlatformAnnotationIcon(type: .marker)
    ) async throws -> (host: MapKitViewHost, view: MKAnnotationView, callout: UIView) {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        addTeardownBlock { @MainActor in window.isHidden = true }
        let host = MapKitViewHost(registrar: messenger, id: 0)
        root.view.addSubview(host.view())
        host.view().frame = root.view.bounds
        host.mapView.frame = root.view.bounds
        host.mapView.setRegion(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1)), animated: false)
        try host.updateAnnotations(
            toAdd: [titledAnnotation("a", title: "Title", subtitle: subtitle, callout: true, icon: icon)],
            toChange: [], idsToRemove: [])
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertTrue(try host.selectAnnotation(annotationId: "a"))
        let annotation = try XCTUnwrap(host.annotationsById["a"])
        for _ in 0..<40 {
            if let view = host.mapView.view(for: annotation),
               let callout = view.subviews.first(where: { String(describing: type(of: $0)).contains("Callout") }) {
                return (host, view, callout)
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTFail("MapKit showed no callout view")
        throw CancellationError()
    }

    /// An image pin: a marker has no size until MapKit has downloaded its
    /// artwork, which takes minutes on a new simulator.
    private var imageIcon: PlatformAnnotationIcon {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let png = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40), format: format).pngData { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        return PlatformAnnotationIcon(type: .image, imageBytes: [UInt8](png), imagePixelRatio: 1)
    }

    private func tap(_ host: MapKitViewHost, _ view: MKAnnotationView, at point: CGPoint) async throws {
        let recognizer = FixedPointCalloutTap(at: point)
        recognizer.annotationId = "a"
        recognizer.annotationView = view
        host.onCalloutTapped(infoWindowTap: recognizer)
        try await Task.sleep(for: .milliseconds(200))
    }

    func testATitleOnlyMarkerShowsATappableCallout() async throws {
        let messenger = NoopMessenger()
        let (host, view, callout) = try await mapWithSelectedCallout(messenger, subtitle: nil)

        try await tap(host, view, at: CGPoint(x: callout.frame.midX, y: callout.frame.midY))
        XCTAssertEqual(messenger.sent("onCalloutTap"), 1)
    }

    func testTappingTheSelectedPinIsNotACalloutTap() async throws {
        let messenger = NoopMessenger()
        let (host, view, callout) = try await mapWithSelectedCallout(messenger, icon: imageIcon)

        try await tap(host, view, at: CGPoint(x: view.bounds.midX, y: view.bounds.midY))
        XCTAssertEqual(messenger.sent("onCalloutTap"), 0)

        try await tap(host, view, at: CGPoint(x: callout.frame.midX, y: callout.frame.midY))
        XCTAssertEqual(messenger.sent("onCalloutTap"), 1)
    }

    /// The pin/callout split above rests on this: an OS release that moves the
    /// callout over the pin must fail here, not silently swallow callout taps.
    func testMapKitKeepsTheCalloutOutsideTheAnnotationViewsBounds() async throws {
        for icon in [imageIcon, PlatformAnnotationIcon(type: .marker)] {
            let (_, view, callout) = try await mapWithSelectedCallout(NoopMessenger(), icon: icon)

            XCTAssertFalse(
                view.bounds.insetBy(dx: 1, dy: 1).intersects(callout.frame),
                "callout \(callout.frame) overlaps the \(icon.type) pin \(view.bounds)")
        }
    }

    func testRecognizerDoesNotKeepItsViewAlive() throws {
        let host = MapKitViewHost(registrar: NoopMessenger(), id: 0)
        try host.updateAnnotations(
            toAdd: [titledAnnotation("a", title: "A", callout: true)], toChange: [], idsToRemove: [])
        weak var released: MKAnnotationView?
        autoreleasepool {
            let view = MKMarkerAnnotationView(annotation: host.annotationsById["a"], reuseIdentifier: nil)
            host.mapView(host.mapView, didSelect: view)
            XCTAssertEqual((view.gestureRecognizers ?? []).filter { $0 is InfoWindowTapGestureRecognizer }.count, 1)
            released = view
        }

        XCTAssertNil(released, "the recognizer retains its view, a cycle only didDeselect broke")
    }

    func testAChangedTitleReachesTheVisibleCallout() async throws {
        let (host, view, _) = try await mapWithSelectedCallout(NoopMessenger(), subtitle: nil)

        func labels(_ root: UIView) -> [String] {
            root.subviews.flatMap(labels) + [(root as? UILabel)?.text].compactMap { $0 }
        }
        XCTAssertTrue(labels(view).contains("Title"), "\(labels(view))")

        try host.updateAnnotations(
            toAdd: [], toChange: [titledAnnotation("a", title: "Changed", callout: true)], idsToRemove: [])
        try await Task.sleep(for: .milliseconds(500))

        XCTAssertTrue(labels(view).contains("Changed"), "stale callout: \(labels(view))")
    }
}

/// MapKit's raw values, spelled out: a second source for the plugin's mapping.
private let iOS27Categories: [(PlatformPointOfInterestCategory, String)] = [
    (.airportTerminal, "MKPOICategoryAirportTerminal"),
    (.automotiveDealership, "MKPOICategoryAutomotiveDealership"),
    (.commercialVehicleDealership, "MKPOICategoryCommercialVehicleDealership"),
    (.informationBooth, "MKPOICategoryInformationBooth"),
    (.motorbikeDealership, "MKPOICategoryMotorbikeDealership"),
    (.picnicArea, "MKPOICategoryPicnicArea"),
    (.rangerStation, "MKPOICategoryRangerStation"),
    (.restArea, "MKPOICategoryRestArea"),
    (.scenicView, "MKPOICategoryScenicView"),
    (.ticketOffice, "MKPOICategoryTicketOffice"),
    (.visitorCenter, "MKPOICategoryVisitorCenter"),
]

final class PointOfInterestCategoryTests: XCTestCase {
    func testEveryCategoryRoundTripsWhereTheOSHasIt() {
        for wire in PlatformPointOfInterestCategory.allCases {
            guard let mk = wire.mkCategory else { continue }
            XCTAssertEqual(PlatformPointOfInterestCategory(mkCategory: mk), wire, "\(wire)")
        }
    }

    func testIOS27CategoriesMapToMapKitsRawValuesOnlyOnIOS27() {
        for (wire, rawValue) in iOS27Categories {
            if #available(iOS 27.0, *) {
                XCTAssertEqual(wire.mkCategory?.rawValue, rawValue, "\(wire)")
                XCTAssertEqual(PlatformPointOfInterestCategory(mkCategory: MKPointOfInterestCategory(rawValue: rawValue)), wire)
            } else {
                XCTAssertNil(wire.mkCategory, "\(wire)")
            }
        }
    }

    func testUnavailableCategoryErrorNamesTheOSThatIntroducedIt() {
        for (wire, os) in [(PlatformPointOfInterestCategory.golf, "iOS 18 / macOS 15"), (.picnicArea, "iOS 27 / macOS 27")] {
            let filter = PlatformPointOfInterestFilter(mode: .including, categories: [.cafe, wire])
            XCTAssertThrowsError(try FlutterMapView.poiFilter(from: filter, category: { $0 == wire ? nil : $0.mkCategory })) { error in
                let error = error as? MapKitHostError
                XCTAssertEqual(error?.code, "unavailable-poi-category")
                XCTAssertEqual(error?.message, "MKPointOfInterestCategory.\(wire) needs \(os).")
            }
        }
    }
}
