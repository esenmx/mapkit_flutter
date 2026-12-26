import Cocoa
import FlutterMacOS
import MapKit
import XCTest
@testable import mapkit_flutter

typealias RecordingMessenger = NoopMessenger

private func annotation(_ id: String, title: String? = nil, callout: Bool = false) -> PlatformAnnotation {
    PlatformAnnotation(
        id: id,
        coordinate: PlatformCoordinate(latitude: 1, longitude: 2),
        icon: PlatformAnnotationIcon(type: .marker),
        title: title,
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

private func configuration(
    scale: Bool = false,
    tracking: PlatformUserTrackingMode = .none,
    kind: PlatformMapKind = .standard,
    trackingButton: Bool = false,
    userLocation: Bool = false
) -> PlatformMapConfiguration {
    PlatformMapConfiguration(
        kind: kind,
        emphasisStyle: .standard,
        elevationStyle: .flat,
        showsTraffic: false,
        showsCompass: true,
        showsScale: scale,
        showsUserLocation: userLocation,
        showsUserTrackingButton: trackingButton,
        userTrackingMode: tracking,
        insetsLayoutMarginsFromSafeArea: true,
        isRotateEnabled: true,
        isScrollEnabled: true,
        isZoomEnabled: true,
        isPitchEnabled: true,
        clusterConsumesTapEvents: false,
        selectableMapFeatures: []
    )
}

private func circle(
    _ id: String, zIndex: Int64 = 0, hidden: Bool = false, level: PlatformOverlayLevel = .aboveRoads
) -> PlatformCircle {
    PlatformCircle(
        id: id,
        center: PlatformCoordinate(latitude: 0, longitude: 0),
        radius: 50_000,
        fillColorArgb: 0xFF00_00FF,
        strokeColorArgb: 0xFF00_00FF,
        lineWidth: 1,
        zIndex: zIndex,
        isHidden: hidden,
        consumeTapEvents: true,
        level: level
    )
}

@MainActor
final class RunnerTests: XCTestCase {
    func testDisposeRemovesEveryHandler() throws {
        let messenger = RecordingMessenger(id: 77)
        let host = MapKitViewHost(registrar: messenger, id: 77)
        host.mapView.showsUserLocation = true
        XCTAssertNotNil(
            MapKitHostApiSetup.pigeonResolveInstance(
                engineId: messenger.engineIdentifier, affinityKey: .min, name: "77"))

        try host.dispose()

        XCTAssertNil(
            MapKitHostApiSetup.pigeonResolveInstance(
                engineId: messenger.engineIdentifier, affinityKey: .min, name: "77"))
        XCTAssertNil(host.mapView.delegate)
        XCTAssertFalse(host.mapView.showsUserLocation)
    }

    func testDeinitUnregistersHostWithoutExplicitDispose() {
        let messenger = RecordingMessenger(id: 78)
        autoreleasepool {
            let host = MapKitViewHost(registrar: messenger, id: 78)
            _ = host
            XCTAssertNotNil(
                MapKitHostApiSetup.pigeonResolveInstance(
                    engineId: messenger.engineIdentifier, affinityKey: .min, name: "78"))
        }
        XCTAssertNil(
            MapKitHostApiSetup.pigeonResolveInstance(
                engineId: messenger.engineIdentifier, affinityKey: .min, name: "78"))
    }

    func testGeodesicPolylineIsSafeToStyle() {
        let polyline = makeStyledPolyline(fromPlatform: PlatformPolyline(
            id: "arc",
            coordinates: [
                PlatformCoordinate(latitude: 40.6, longitude: -73.8),
                PlatformCoordinate(latitude: 51.5, longitude: -0.1),
            ],
            strokeColorArgb: 0xFF00_00FF,
            lineWidth: 2,
            lineCap: .round,
            lineJoin: .round,
            isHidden: false,
            consumeTapEvents: false,
            isGeodesic: true,
            level: .aboveRoads,
            zIndex: 0,
            lineDashPattern: [6, 3]
        ))

        XCTAssertEqual(polyline.dashPattern, [6, 3])
        XCTAssertGreaterThan(polyline.pointCount, 2)
    }

    func testPolygonSnapshotOutlineIsOneClosedRing() {
        let polygon = FlutterPolygon(fromPlatform: PlatformPolygon(
            id: "triangle",
            coordinates: [
                PlatformCoordinate(latitude: 0, longitude: 0),
                PlatformCoordinate(latitude: 1, longitude: 0),
                PlatformCoordinate(latitude: 0, longitude: 1),
            ],
            interiorPolygons: [],
            fillColorArgb: 0xFF00_00FF,
            strokeColorArgb: 0xFF00_00FF,
            lineWidth: 1,
            zIndex: 0,
            isHidden: false,
            consumeTapEvents: false,
            level: .aboveRoads
        ))
        var elements: [String] = []

        polygon.outlinePath { CGPoint(x: $0.longitude, y: $0.latitude) }.applyWithBlock { element in
            let e = element.pointee
            switch e.type {
            case .moveToPoint: elements.append("M\(e.points[0].x),\(e.points[0].y)")
            case .addLineToPoint: elements.append("L\(e.points[0].x),\(e.points[0].y)")
            case .closeSubpath: elements.append("Z")
            default: elements.append("?")
            }
        }

        XCTAssertEqual(elements, ["M0.0,0.0", "L0.0,1.0", "L1.0,0.0", "Z"])
    }

    func testCalloutToggleReachesNative() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        try host.updateAnnotations(toAdd: [annotation("a")], toChange: [], idsToRemove: [])

        try host.updateAnnotations(toAdd: [], toChange: [annotation("a", callout: true)], idsToRemove: [])

        XCTAssertEqual(host.annotationsById["a"]?.calloutConsumesTapEvents, true)
    }

    func testFirstUpdateAfterDragApplies() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        try host.updateAnnotations(toAdd: [annotation("a", title: "A")], toChange: [], idsToRemove: [])
        let view = MKAnnotationView(annotation: host.annotationsById["a"], reuseIdentifier: nil)
        host.mapView(host.mapView, annotationView: view, didChange: .ending, fromOldState: .dragging)

        try host.updateAnnotations(toAdd: [], toChange: [annotation("a", title: "B")], idsToRemove: [])

        XCTAssertEqual(host.annotationsById["a"]?.title, "B")
    }

    func testCalloutOffsetIgnoresViewPosition() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        let flutterAnnotation = try FlutterAnnotation(fromPlatform: annotation("a"))
        let view = MKAnnotationView(annotation: flutterAnnotation, reuseIdentifier: nil)
        view.frame = CGRect(x: 300, y: 120, width: 40, height: 40)

        host.initInfoWindow(annotation: flutterAnnotation, annotationView: view)

        XCTAssertEqual(view.calloutOffset, .zero)
    }

    func testHiddenOverlayDoesNotConsumeTap() async throws {
        let messenger = RecordingMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        try host.updateCircles(toAdd: [circle("hidden", hidden: true)], toChange: [], idsToRemove: [])
        let mapTap = messenger.expectation(for: "onMapTap", in: self)

        TouchHandler.handleMapTap(
            at: CLLocationCoordinate2D(latitude: 0, longitude: 0), flutterApi: host.flutterApi, in: host.mapView)

        await fulfillment(of: [mapTap], timeout: 2)
        XCTAssertTrue(messenger.args(of: "onCircleTap").isEmpty)
    }

    func testOnlyTopMostOverlayReceivesTap() async throws {
        let messenger = RecordingMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        try host.updateCircles(
            toAdd: [circle("high", zIndex: 1), circle("low", zIndex: 0)], toChange: [], idsToRemove: [])
        let circleTap = messenger.expectation(for: "onCircleTap", in: self)

        TouchHandler.handleMapTap(
            at: CLLocationCoordinate2D(latitude: 0, longitude: 0), flutterApi: host.flutterApi, in: host.mapView)

        await fulfillment(of: [circleTap], timeout: 2)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(messenger.args(of: "onCircleTap").map { $0.compactMap { $0 as? String } }, [["high"]])
    }

    func testTrackingModeReappliedOnlyWhenItChanges() throws {
        let view = CountingMapView()

        try view.apply(configuration: configuration(tracking: .follow))
        try view.apply(configuration: configuration(scale: true, tracking: .follow))
        XCTAssertEqual(view.trackingModeSets, 1)

        try view.apply(configuration: configuration(scale: true, tracking: .none))
        XCTAssertEqual(view.trackingModeSets, 2)
    }

    func testLabelsLevelOverlayTakesTapBeforeRoadsLevel() async throws {
        let messenger = RecordingMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        try host.updateCircles(
            toAdd: [circle("roads", zIndex: 5, level: .aboveRoads), circle("labels", zIndex: 0, level: .aboveLabels)],
            toChange: [], idsToRemove: [])
        let circleTap = messenger.expectation(for: "onCircleTap", in: self)

        TouchHandler.handleMapTap(
            at: CLLocationCoordinate2D(latitude: 0, longitude: 0), flutterApi: host.flutterApi, in: host.mapView)

        await fulfillment(of: [circleTap], timeout: 2)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(messenger.args(of: "onCircleTap").map { $0.compactMap { $0 as? String } }, [["labels"]])
    }

    func testSnapshotInputCarriesMapConfigurationAndAppearance() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        try host.mapView.apply(configuration: configuration(kind: .imagery))
        host.mapView.appearance = NSAppearance(named: .darkAqua)

        let input = host.snapshotInput(PlatformSnapshotOptions(
            showsPointsOfInterest: true, showsAnnotations: false, showsOverlays: false))
        let options = try MapKitViewHost.makeSnapshotOptions(input)

        XCTAssertTrue(options.preferredConfiguration is MKImageryMapConfiguration)
        XCTAssertEqual(options.appearance?.name, .darkAqua)
    }

    func testAddingATileOverlayIdTwiceThrowsAndKeepsTheFirst() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        let tiles = PlatformTileOverlay(
            id: "osm",
            urlTemplate: "https://tile.example.com/{z}/{x}/{y}.png",
            minimumZ: 0,
            maximumZ: 19,
            tileSize: 256,
            canReplaceMapContent: false,
            alpha: 1,
            level: .aboveRoads
        )

        try host.addTileOverlay(overlay: tiles)
        XCTAssertThrowsError(try host.addTileOverlay(overlay: tiles)) { error in
            XCTAssertEqual((error as? MapKitHostError)?.code, "duplicate-id")
        }

        XCTAssertEqual(host.mapView.overlays.count, 1)
        XCTAssertTrue(try host.removeTileOverlay(tileOverlayId: "osm"))
        XCTAssertFalse(try host.removeTileOverlay(tileOverlayId: "osm"))
        XCTAssertEqual(host.mapView.overlays.count, 0)
    }

    func testTrackingButtonAppliesOnMacOS() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)

        try host.mapView.apply(configuration: configuration(trackingButton: true))

        XCTAssertTrue(host.mapView.showsUserTrackingButton)
    }

    func testSnapshotOptionsFollowMapStyleCameraAndAppearance() throws {
        let input = MapKitViewHost.SnapshotInput(
            region: MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 37.33, longitude: -122.0),
                span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)),
            size: CGSize(width: 200, height: 200),
            displayScale: 0,
            camera: PlatformMapCamera(
                centerCoordinate: PlatformCoordinate(latitude: 37.33, longitude: -122.0),
                distance: 2000,
                heading: 90,
                pitch: 30),
            configuration: configuration(kind: .imagery),
            isDark: true,
            options: PlatformSnapshotOptions(
                showsPointsOfInterest: true, showsAnnotations: false, showsOverlays: false))

        let options = try MapKitViewHost.makeSnapshotOptions(input)

        XCTAssertTrue(options.preferredConfiguration is MKImageryMapConfiguration)
        XCTAssertEqual(options.camera.heading, 90, accuracy: 0.001)
        XCTAssertEqual(options.appearance?.name, .darkAqua)
    }

    func testSelectAndDeselectReachDart() async throws {
        let messenger = RecordingMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        try host.updateAnnotations(toAdd: [annotation("a")], toChange: [], idsToRemove: [])
        let view = MKMarkerAnnotationView(annotation: host.annotationsById["a"], reuseIdentifier: nil)
        let selected = messenger.expectation(for: "onAnnotationSelect", in: self)
        let deselected = messenger.expectation(for: "onAnnotationDeselect", in: self)

        host.mapView(host.mapView, didSelect: view)
        host.mapView(host.mapView, didDeselect: view)

        await fulfillment(of: [selected, deselected], timeout: 2, enforceOrder: true)
        XCTAssertNil(host.currentlySelectedAnnotation)
    }

    func testVisibleRegionChangeStreamsCamera() async throws {
        let messenger = RecordingMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        try await Task.sleep(for: .milliseconds(200))
        let before = messenger.args(of: "onCameraMove").count
        let moved = messenger.expectation(for: "onCameraMove", in: self)

        (host as MKMapViewDelegate).mapViewDidChangeVisibleRegion?(host.mapView)

        await fulfillment(of: [moved], timeout: 2)
        XCTAssertEqual(messenger.args(of: "onCameraMove").count, before + 1)
    }

    func testCrossTypeOverlaysShareIdIndependently() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        let poly = PlatformPolyline(
            id: "zone",
            coordinates: [
                PlatformCoordinate(latitude: 0, longitude: 0),
                PlatformCoordinate(latitude: 1, longitude: 1),
            ],
            strokeColorArgb: 0xFF00_00FF,
            lineWidth: 2,
            lineCap: .round,
            lineJoin: .round,
            isHidden: false,
            consumeTapEvents: false,
            isGeodesic: false,
            level: .aboveRoads,
            zIndex: 0
        )
        let gon = PlatformPolygon(
            id: "zone",
            coordinates: [
                PlatformCoordinate(latitude: 0, longitude: 0),
                PlatformCoordinate(latitude: 1, longitude: 0),
                PlatformCoordinate(latitude: 0, longitude: 1),
            ],
            interiorPolygons: [],
            fillColorArgb: 0xFF00_00FF,
            strokeColorArgb: 0xFF00_00FF,
            lineWidth: 1,
            zIndex: 0,
            isHidden: false,
            consumeTapEvents: false,
            level: .aboveRoads
        )

        try host.updatePolylines(toAdd: [poly], toChange: [], idsToRemove: [])
        try host.updatePolygons(toAdd: [gon], toChange: [], idsToRemove: [])
        try host.updateCircles(toAdd: [circle("zone")], toChange: [], idsToRemove: [])
        XCTAssertEqual(host.mapView.overlays.count, 3)

        try host.updatePolylines(toAdd: [], toChange: [], idsToRemove: ["zone"])
        XCTAssertEqual(host.mapView.overlays.count, 2)
        XCTAssertNil(host.polylinesById["zone"])
        XCTAssertNotNil(host.polygonsById["zone"])
        XCTAssertNotNil(host.circlesById["zone"])
    }

    func testPolygonOutlineIncludesInteriorHoleAndEvenOddFillRule() {
        let polygon = FlutterPolygon(fromPlatform: PlatformPolygon(
            id: "donut",
            coordinates: [
                PlatformCoordinate(latitude: 0, longitude: 0),
                PlatformCoordinate(latitude: 4, longitude: 0),
                PlatformCoordinate(latitude: 0, longitude: 4),
            ],
            interiorPolygons: [
                [
                    PlatformCoordinate(latitude: 1, longitude: 1),
                    PlatformCoordinate(latitude: 2, longitude: 1),
                    PlatformCoordinate(latitude: 1, longitude: 2),
                ],
            ],
            fillColorArgb: 0xFF00_00FF,
            strokeColorArgb: 0xFF00_00FF,
            lineWidth: 1,
            zIndex: 0,
            isHidden: false,
            consumeTapEvents: false,
            level: .aboveRoads
        ))
        var elements: [String] = []
        polygon.outlinePath { CGPoint(x: $0.longitude, y: $0.latitude) }.applyWithBlock { element in
            let e = element.pointee
            switch e.type {
            case .moveToPoint: elements.append("M\(e.points[0].x),\(e.points[0].y)")
            case .addLineToPoint: elements.append("L\(e.points[0].x),\(e.points[0].y)")
            case .closeSubpath: elements.append("Z")
            default: elements.append("?")
            }
        }

        XCTAssertEqual(
            elements,
            ["M0.0,0.0", "L0.0,4.0", "L4.0,0.0", "Z", "M1.0,1.0", "L1.0,2.0", "L2.0,1.0", "Z"]
        )
    }

    func testSelectionReportsWhetherItTook() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        var hidden = annotation("hidden")
        hidden = PlatformAnnotation(
            id: hidden.id,
            coordinate: hidden.coordinate,
            icon: hidden.icon,
            calloutConsumesTapEvents: false,
            consumeTapEvents: false,
            isEnabled: true,
            alpha: 1,
            anchorPointX: 0.5,
            anchorPointY: 1,
            isDraggable: false,
            isHidden: true,
            zPriority: 500,
            collisionMode: .automatic
        )
        try host.updateAnnotations(
            toAdd: [hidden, annotation("unattached"), annotation("visible")], toChange: [], idsToRemove: [])

        XCTAssertFalse(try host.selectAnnotation(annotationId: "hidden"))
        XCTAssertNil(host.currentlySelectedAnnotation)
        XCTAssertFalse(try host.selectAnnotation(annotationId: "missing"))

        if let unattached = host.annotationsById["unattached"] {
            host.mapView.removeAnnotation(unattached)
        }
        XCTAssertFalse(try host.selectAnnotation(annotationId: "unattached"))

        XCTAssertTrue(try host.selectAnnotation(annotationId: "visible"))
        XCTAssertTrue(try host.isAnnotationSelected(annotationId: "visible"))
        XCTAssertTrue(try host.deselectAnnotation(annotationId: "visible"))
        XCTAssertFalse(try host.isAnnotationSelected(annotationId: "visible"))
        XCTAssertFalse(try host.deselectAnnotation(annotationId: "missing"))
    }

    func testIconTypeSwapWhileSelectedSuppressesSelectionCallbacks() async throws {
        let messenger = RecordingMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        try host.updateAnnotations(toAdd: [annotation("a", title: "Pin")], toChange: [], idsToRemove: [])
        let initialView = MKMarkerAnnotationView(annotation: host.annotationsById["a"], reuseIdentifier: nil)
        let initialSelected = messenger.expectation(for: "onAnnotationSelect", in: self)
        host.mapView(host.mapView, didSelect: initialView)
        await fulfillment(of: [initialSelected], timeout: 2)

        let selectCountBefore = messenger.args(of: "onAnnotationSelect").count
        let deselectCountBefore = messenger.args(of: "onAnnotationDeselect").count

        let customIcon = PlatformAnnotation(
            id: "a",
            coordinate: PlatformCoordinate(latitude: 1, longitude: 2),
            icon: pngIcon(),
            title: "Pin",
            calloutConsumesTapEvents: false,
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
        try host.updateAnnotations(toAdd: [], toChange: [customIcon], idsToRemove: [])
        try await Task.sleep(for: .milliseconds(100))

        XCTAssertEqual(messenger.args(of: "onAnnotationSelect").count, selectCountBefore)
        XCTAssertEqual(messenger.args(of: "onAnnotationDeselect").count, deselectCountBefore)
        XCTAssertNil(host.suppressSelectionCallbacksForAnnotationId)
    }

    func testIconTypeSwapToHiddenSendsDeselect() async throws {
        let messenger = RecordingMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        try host.updateAnnotations(toAdd: [annotation("a", title: "Pin")], toChange: [], idsToRemove: [])
        let initialView = MKMarkerAnnotationView(annotation: host.annotationsById["a"], reuseIdentifier: nil)
        let initialSelected = messenger.expectation(for: "onAnnotationSelect", in: self)
        host.mapView(host.mapView, didSelect: initialView)
        await fulfillment(of: [initialSelected], timeout: 2)

        let deselected = messenger.expectation(for: "onAnnotationDeselect", in: self)
        let hiddenCustomIcon = PlatformAnnotation(
            id: "a",
            coordinate: PlatformCoordinate(latitude: 1, longitude: 2),
            icon: pngIcon(),
            title: "Pin",
            calloutConsumesTapEvents: false,
            consumeTapEvents: false,
            isEnabled: true,
            alpha: 1,
            anchorPointX: 0.5,
            anchorPointY: 1,
            isDraggable: true,
            isHidden: true,
            zPriority: 500,
            collisionMode: .automatic
        )
        try host.updateAnnotations(toAdd: [], toChange: [hiddenCustomIcon], idsToRemove: [])
        await fulfillment(of: [deselected], timeout: 2)

        XCTAssertEqual(messenger.args(of: "onAnnotationDeselect").count, 1)
        XCTAssertNil(host.currentlySelectedAnnotation)
    }

    func testTakeSnapshotRejectsZeroSizedMapView() {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        host.mapView.frame = .zero
        let exp = expectation(description: "snapshot fails on zero size")

        host.takeSnapshot(
            options: PlatformSnapshotOptions(
                showsPointsOfInterest: true,
                showsAnnotations: true,
                showsOverlays: true
            )
        ) { result in
            switch result {
            case .success:
                XCTFail("Expected failure for zero-sized map view")
            case .failure(let error as MapKitHostError):
                XCTAssertEqual(error.code, "snapshot-failed")
            case .failure(let error):
                XCTFail("Unexpected error type: \(error)")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 2)
    }
}

@MainActor
final class NaturalApiTests: XCTestCase {
    func testShowsUserLocationAppliesWithoutPrompting() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        try host.mapView.apply(configuration: configuration(userLocation: true))
        XCTAssertTrue(host.mapView.showsUserLocation)
        try host.mapView.apply(configuration: configuration(userLocation: false))
        XCTAssertFalse(host.mapView.showsUserLocation)
    }

    private func polylineHost(lineWidth: Double) throws -> (MapKitViewHost, RecordingMessenger) {
        let messenger = RecordingMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        host.mapView.setRegion(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1)), animated: false)
        let line = PlatformPolyline(
            id: "line",
            coordinates: [PlatformCoordinate(latitude: 0, longitude: -0.4), PlatformCoordinate(latitude: 0, longitude: 0.4)],
            strokeColorArgb: 0xFF00_00FF, lineWidth: lineWidth, lineCap: .round, lineJoin: .round, isHidden: false,
            consumeTapEvents: true, isGeodesic: false, level: .aboveRoads, zIndex: 0)
        try host.updatePolylines(toAdd: [line], toChange: [], idsToRemove: [])
        return (host, messenger)
    }

    private func tap(_ host: MapKitViewHost, pointsBelowLine offset: CGFloat) -> CLLocationCoordinate2D {
        let center = host.mapView.convert(CLLocationCoordinate2D(latitude: 0, longitude: 0), toPointTo: host.mapView)
        return host.mapView.convert(CGPoint(x: center.x, y: center.y + offset), toCoordinateFrom: host.mapView)
    }

    func testWidePolylineTakesTapsAcrossItsVisibleStroke() async throws {
        let (host, messenger) = try polylineHost(lineWidth: 40)
        let polylineTap = messenger.expectation(for: "onPolylineTap", in: self)
        TouchHandler.handleMapTap(at: tap(host, pointsBelowLine: 15), flutterApi: host.flutterApi, in: host.mapView)
        await fulfillment(of: [polylineTap], timeout: 2)
        XCTAssertTrue(messenger.args(of: "onMapTap").isEmpty)
    }

    func testThinPolylineKeepsTheEightPointMinimum() async throws {
        let (host, messenger) = try polylineHost(lineWidth: 2)
        let mapTap = messenger.expectation(for: "onMapTap", in: self)
        TouchHandler.handleMapTap(at: tap(host, pointsBelowLine: 15), flutterApi: host.flutterApi, in: host.mapView)
        await fulfillment(of: [mapTap], timeout: 2)
        XCTAssertTrue(messenger.args(of: "onPolylineTap").isEmpty)
        let polylineTap = messenger.expectation(for: "onPolylineTap", in: self)
        TouchHandler.handleMapTap(at: tap(host, pointsBelowLine: 6), flutterApi: host.flutterApi, in: host.mapView)
        await fulfillment(of: [polylineTap], timeout: 2)
    }

    func testClickOnAnAnnotationViewIsNotAMapTap() async throws {
        let messenger = RecordingMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        let pin = MKAnnotationView(annotation: try FlutterAnnotation(fromPlatform: annotation("a")), reuseIdentifier: nil)
        pin.frame = CGRect(x: 100, y: 100, width: 40, height: 40)
        host.mapView.addSubview(pin)
        let noMapTap = messenger.expectation(for: "onMapTap", in: self)
        noMapTap.isInverted = true

        TouchHandler.handleMapTaps(tap: FixedPointClick(at: CGPoint(x: 120, y: 120)), flutterApi: host.flutterApi, in: host.mapView)

        await fulfillment(of: [noMapTap], timeout: 0.5)
        let mapTap = messenger.expectation(for: "onMapTap", in: self)
        TouchHandler.handleMapTaps(tap: FixedPointClick(at: CGPoint(x: 300, y: 300)), flutterApi: host.flutterApi, in: host.mapView)
        await fulfillment(of: [mapTap], timeout: 2)
    }

    /// The test windows never take the focus, and in a window without it an
    /// annotation view drops the click, unlike the map around it.
    private static let viewsTakeTheFirstClick: Void = {
        let takesIt: @convention(block) (NSView, NSEvent?) -> Bool = { _, _ in true }
        if let method = class_getInstanceMethod(NSView.self, #selector(NSView.acceptsFirstMouse(for:))) {
            method_setImplementation(method, imp_implementationWithBlock(takesIt))
        }
    }()

    private func clickWindow(_ host: MapKitViewHost) -> NSWindow {
        Self.viewsTakeTheFirstClick
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host.mapView
        window.orderBack(nil)
        addTeardownBlock { @MainActor in window.close() }
        return window
    }

    private func click(
        _ window: NSWindow, count: Int, at point: NSPoint = NSPoint(x: 200, y: 200),
        types: [NSEvent.EventType] = [.leftMouseDown, .leftMouseUp]
    ) throws {
        for type in types {
            window.sendEvent(try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, clickCount: count, pressure: 1)))
        }
    }

    // TODO(P3): got no tap once in 20 runs, beside an iOS build and a booting
    // simulator. A main thread stalled between press and release isn't the cause.
    func testSingleClickIsAMapTap() async throws {
        let messenger = RecordingMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        let window = clickWindow(host)
        let mapTap = messenger.expectation(for: "onMapTap", in: self)

        try click(window, count: 1)

        await fulfillment(of: [mapTap], timeout: NSEvent.doubleClickInterval + 2)
    }

    func testDoubleClickIsNotAMapTap() async throws {
        let messenger = RecordingMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        let window = clickWindow(host)
        let noMapTap = messenger.expectation(for: "onMapTap", in: self)
        noMapTap.isInverted = true

        try click(window, count: 1)
        try click(window, count: 2)

        await fulfillment(of: [noMapTap], timeout: NSEvent.doubleClickInterval + 1)
    }

    func testDoubleClickStillZoomsTheMap() async throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        let window = clickWindow(host)
        host.mapView.setRegion(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            span: MKCoordinateSpan(latitudeDelta: 10, longitudeDelta: 10)), animated: false)
        let before = host.mapView.camera.centerCoordinateDistance

        try click(window, count: 1)
        try click(window, count: 2)
        try await Task.sleep(for: .seconds(1.5))

        XCTAssertLessThan(host.mapView.camera.centerCoordinateDistance, before * 0.9)
    }

    func testAClickSelectsAPin() async throws {
        let messenger = RecordingMessenger()
        let (host, window) = try await shownMap(messenger, [
            titledAnnotation("plain", title: "P", icon: pngIcon(width: 40, height: 40), latitude: 1, longitude: 1),
        ])
        let pin = try await shownView(host, try XCTUnwrap(host.annotationsById["plain"]))

        try click(window, count: 1, at: centre(pin))
        try await waitForMapKitsSelection()

        XCTAssertEqual(pinEvents(messenger), ["onAnnotationSelect plain"])
        XCTAssertTrue(try host.isAnnotationSelected(annotationId: "plain"))
    }

    func testADragMovesASelectedPinAndNotTheMap() async throws {
        let messenger = RecordingMessenger()
        let (host, window) = try await shownMap(messenger, [
            titledAnnotation(
                "pin", icon: pngIcon(width: 40, height: 40), latitude: 1, longitude: 1, draggable: true),
        ])
        let annotation = try XCTUnwrap(host.annotationsById["pin"])
        let from = centre(try await shownView(host, annotation))
        XCTAssertTrue(try host.selectAnnotation(annotationId: "pin"))
        try await Task.sleep(for: .milliseconds(500))
        let camera = host.mapView.centerCoordinate.longitude

        try click(window, count: 1, at: from, types: [.leftMouseDown])
        try await Task.sleep(for: .milliseconds(300))
        for step in 1...10 {
            try click(window, count: 1, at: NSPoint(x: from.x + CGFloat(step * 4), y: from.y), types: [.leftMouseDragged])
            try await Task.sleep(for: .milliseconds(20))
        }
        try click(window, count: 1, at: NSPoint(x: from.x + 40, y: from.y), types: [.leftMouseUp])
        try await waitForMapKitsSelection()

        XCTAssertEqual(
            pinEvents(messenger).filter { $0.contains("Drag") }, ["onAnnotationDragStart pin", "onAnnotationDragEnd pin"])
        XCTAssertEqual(annotation.coordinate.longitude, 2, accuracy: 0.05)
        XCTAssertEqual(host.mapView.centerCoordinate.longitude, camera)
        XCTAssertEqual(messenger.sent("onMapLongPress"), 0)
    }

    func testAClickOnADisabledPinIsAMapTap() async throws {
        let messenger = RecordingMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        let disabled = try FlutterAnnotation(fromPlatform: titledAnnotation("a", enabled: false))
        let pin = MKAnnotationView(annotation: disabled, reuseIdentifier: nil)
        pin.frame = CGRect(x: 100, y: 100, width: 40, height: 40)
        host.mapView.addSubview(pin)
        let mapTap = messenger.expectation(for: "onMapTap", in: self)

        TouchHandler.handleMapTaps(
            tap: FixedPointClick(at: CGPoint(x: 120, y: 120)), flutterApi: host.flutterApi, in: host.mapView)

        await fulfillment(of: [mapTap], timeout: 2)
    }

    /// Not at 0°,0°: there MapKit parks the view of a macOS pin at the corner of the world.
    private var tapPin: PlatformAnnotation {
        titledAnnotation(
            "tap", title: "T", icon: pngIcon(width: 40, height: 40), latitude: 1, longitude: 1, consumesTaps: true)
    }

    /// A map in a window with `annotations` on screen, spanning 10° around 0°,0°.
    private func shownMap(
        _ messenger: RecordingMessenger, _ annotations: [PlatformAnnotation], clustersConsumeTaps: Bool = false
    ) async throws -> (host: MapKitViewHost, window: NSWindow) {
        let host = MapKitViewHost(registrar: messenger, id: 0)
        let window = clickWindow(host)
        try host.updateMapConfiguration(configuration: mapConfiguration(clustersConsumeTaps: clustersConsumeTaps))
        host.mapView.setRegion(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            span: MKCoordinateSpan(latitudeDelta: 10, longitudeDelta: 10)), animated: false)
        try host.updateAnnotations(toAdd: annotations, toChange: [], idsToRemove: [])
        if !clustersConsumeTaps {
            for annotation in host.annotationsById.values { _ = try await shownView(host, annotation) }
        }
        return (host, window)
    }

    private func shownView(_ host: MapKitViewHost, _ annotation: MKAnnotation) async throws -> MKAnnotationView {
        for _ in 0..<100 {
            if let view = host.mapView.view(for: annotation), !view.bounds.isEmpty,
               host.mapView.bounds.contains(view.convert(view.bounds, to: host.mapView)) { return view }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTFail("MapKit drew no view for \(annotation)")
        throw CancellationError()
    }

    /// The centre of `view` in window coordinates.
    private func centre(_ view: MKAnnotationView) -> NSPoint {
        view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
    }

    private func pinEvents(_ messenger: RecordingMessenger) -> [String] {
        messenger.sent.filter { $0.method.hasPrefix("onAnnotation") || $0.method == "onClusterTap" }
            .map { "\($0.method) \($0.args.first.flatMap { $0 as? String } ?? "")" }
    }

    /// Longer than MapKit takes to rule out a double click and select.
    private func waitForMapKitsSelection() async throws {
        try await Task.sleep(for: .seconds(NSEvent.doubleClickInterval + 0.7))
    }

    func testAClickOnAConsumingPinIsOneInstantTap() async throws {
        let messenger = RecordingMessenger()
        let (host, window) = try await shownMap(
            messenger, [tapPin])
        let pin = try await shownView(host, try XCTUnwrap(host.annotationsById["tap"]))

        try click(window, count: 1, at: centre(pin))
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(pinEvents(messenger), ["onAnnotationTap tap"])

        try await waitForMapKitsSelection()
        XCTAssertEqual(pinEvents(messenger), ["onAnnotationTap tap"])
        XCTAssertEqual(messenger.sent("onMapTap"), 0)
        XCTAssertFalse(try host.isAnnotationSelected(annotationId: "tap"))
    }

    /// MapKit opens nothing for a disabled view, whatever `selectedAnnotations` says.
    func testSelectAnnotationOpensADisabledPin() async throws {
        let pin = titledAnnotation("a", title: "A", icon: pngIcon(), latitude: 1, longitude: 1, enabled: false)
        let (host, _) = try await shownMap(RecordingMessenger(), [pin])
        let view = try await shownView(host, try XCTUnwrap(host.annotationsById["a"]))

        XCTAssertTrue(try host.selectAnnotation(annotationId: "a"))
        try await Task.sleep(for: .milliseconds(200))

        XCTAssertTrue(view.isSelected)
        XCTAssertFalse(view.isEnabled)

        // The same before MapKit has made the view.
        try host.updateAnnotations(toAdd: [pin], toChange: [], idsToRemove: [])
        XCTAssertTrue(try host.selectAnnotation(annotationId: "a"))
        try await Task.sleep(for: .seconds(1))
        let next = try await shownView(host, try XCTUnwrap(host.annotationsById["a"]))
        XCTAssertTrue(next.isSelected)
        XCTAssertFalse(next.isEnabled)
    }

    func testARestyleLeavesAPinHiddenThatCollides() async throws {
        let low = { (alpha: Double) in
            titledAnnotation(
                "low", icon: pngIcon(width: 40), latitude: 1, longitude: 1, alpha: alpha, displayPriority: 250)
        }
        let (host, _) = try await shownMap(RecordingMessenger(), [low(1)])
        let view = try await shownView(host, try XCTUnwrap(host.annotationsById["low"]))
        try host.updateAnnotations(
            toAdd: [titledAnnotation("high", icon: pngIcon(width: 40), latitude: 1, longitude: 1, displayPriority: 1000)],
            toChange: [], idsToRemove: [])
        try await Task.sleep(for: .seconds(2))
        XCTAssertTrue(view.isHidden, "MapKit hides the lower priority")

        try host.updateAnnotations(toAdd: [], toChange: [low(0.5)], idsToRemove: [])
        try await Task.sleep(for: .milliseconds(500))

        XCTAssertEqual(view.alphaValue, 0.5, accuracy: 0.01)
        XCTAssertTrue(view.isHidden)
    }

    func testAClickOnTheBalloonOfASelectedMarkerIsATap() async throws {
        let messenger = RecordingMessenger()
        let (host, window) = try await shownMap(messenger, [
            titledAnnotation(
                "a", title: "A", icon: PlatformAnnotationIcon(type: .marker), latitude: 1, longitude: 1, consumesTaps: true),
        ])
        let view = try await shownView(host, try XCTUnwrap(host.annotationsById["a"]))
        XCTAssertTrue(try host.selectAnnotation(annotationId: "a"))
        try await waitForMapKitsSelection()

        // Above the view's bounds, in the middle of the enlarged balloon.
        let middle = NSPoint(x: view.bounds.midX, y: view.isFlipped ? -20 : view.bounds.maxY + 20)
        try click(window, count: 1, at: view.convert(middle, to: nil))
        try await waitForMapKitsSelection()

        XCTAssertEqual(pinEvents(messenger), ["onAnnotationSelect a", "onAnnotationTap a"])
        XCTAssertTrue(try host.isAnnotationSelected(annotationId: "a"))
    }

    /// MapKit has a press recognizer of its own, 0.125 seconds; the map's takes 0.25.
    func testASlowClickOnAConsumingPinIsOneTap() async throws {
        let messenger = RecordingMessenger()
        let (host, window) = try await shownMap(messenger, [
            tapPin,
            titledAnnotation("open", title: "O", icon: pngIcon(width: 40, height: 40), latitude: -3, longitude: 3),
        ])
        XCTAssertTrue(try host.selectAnnotation(annotationId: "open"))
        let pin = centre(try await shownView(host, try XCTUnwrap(host.annotationsById["tap"])))
        try await waitForMapKitsSelection()

        for (held, longPresses) in [(180, 0), (350, 1)] {
            let before = pinEvents(messenger).count
            try click(window, count: 1, at: pin, types: [.leftMouseDown])
            try await Task.sleep(for: .milliseconds(held))
            XCTAssertEqual(pinEvents(messenger).dropFirst(before), [], "the button is still down after \(held) ms")
            try click(window, count: 1, at: pin, types: [.leftMouseUp])
            try await waitForMapKitsSelection()

            XCTAssertEqual(pinEvents(messenger).dropFirst(before), ["onAnnotationTap tap"], "held \(held) ms")
            XCTAssertTrue(try host.isAnnotationSelected(annotationId: "open"), "held \(held) ms")
            XCTAssertEqual(messenger.sent("onMapLongPress"), longPresses, "held \(held) ms")
        }
    }

    func testALongPressOnAConsumingPinIsNoTap() async throws {
        let messenger = RecordingMessenger()
        let (host, window) = try await shownMap(messenger, [tapPin])
        let pin = centre(try await shownView(host, try XCTUnwrap(host.annotationsById["tap"])))

        try click(window, count: 1, at: pin, types: [.leftMouseDown])
        try await Task.sleep(for: .milliseconds(900))
        try click(window, count: 1, at: pin, types: [.leftMouseUp])
        try await waitForMapKitsSelection()

        XCTAssertEqual(messenger.sent("onMapLongPress"), 1)
        XCTAssertEqual(pinEvents(messenger), [])
    }

    /// On macOS 27.0 MapKit selects during a press; later the map's own long
    /// press holds that back, so it is off here.
    func testASelectionDuringAPressIsNoTap() async throws {
        let messenger = RecordingMessenger()
        let (host, window) = try await shownMap(messenger, [tapPin])
        let pin = centre(try await shownView(host, try XCTUnwrap(host.annotationsById["tap"])))
        let ownPress = host.mapView.gestureRecognizers.filter { $0.action == #selector(FlutterMapView.longTap) }
        XCTAssertEqual(ownPress.count, 1)
        ownPress.forEach { $0.isEnabled = false }

        for held in [350, 900] {
            let before = pinEvents(messenger).count
            try click(window, count: 1, at: pin, types: [.leftMouseDown])
            try await Task.sleep(for: .milliseconds(held))
            XCTAssertEqual(pinEvents(messenger).dropFirst(before), [], "the button is still down after \(held) ms")
            try click(window, count: 1, at: pin, types: [.leftMouseUp])
            try await waitForMapKitsSelection()

            XCTAssertEqual(
                pinEvents(messenger).dropFirst(before), held < 500 ? ["onAnnotationTap tap"] : [], "held \(held) ms")
            XCTAssertFalse(try host.isAnnotationSelected(annotationId: "tap"), "held \(held) ms")
        }
    }

    func testAClickOnACalloutIsNoTapOnThePinBelowIt() async throws {
        let messenger = RecordingMessenger()
        let (host, window) = try await shownMap(messenger, [
            titledAnnotation("open", title: "Callout", icon: pngIcon(width: 40, height: 40), latitude: 1, longitude: 1),
        ])
        let open = try await shownView(host, try XCTUnwrap(host.annotationsById["open"]))
        XCTAssertTrue(try host.selectAnnotation(annotationId: "open"))
        try await waitForMapKitsSelection()
        let callout = try XCTUnwrap(open.subviews.first, "no callout")
        let middle = callout.convert(NSPoint(x: callout.bounds.midX, y: callout.bounds.midY), to: host.mapView)
        // A pin stands on its coordinate: 20 points lower, its middle is at `middle`.
        let foot = NSPoint(x: middle.x, y: middle.y + (host.mapView.isFlipped ? 20 : -20))
        let coordinate = host.mapView.convert(foot, toCoordinateFrom: host.mapView)
        try host.updateAnnotations(toAdd: [
            titledAnnotation(
                "below", icon: pngIcon(width: 40, height: 40), latitude: coordinate.latitude,
                longitude: coordinate.longitude, consumesTaps: true, zPriority: 100),
        ], toChange: [], idsToRemove: [])
        let below = try await shownView(host, try XCTUnwrap(host.annotationsById["below"]))
        XCTAssertIdentical(TouchHandler.annotationView(at: middle, in: host.mapView), below)

        try click(window, count: 1, at: host.mapView.convert(middle, to: nil))
        try await waitForMapKitsSelection()

        XCTAssertEqual(messenger.sent("onAnnotationTap"), 0)
        XCTAssertTrue(try host.isAnnotationSelected(annotationId: "open"))
    }

    func testWhereConsumingPinsOverlapTheOneDrawnOnTopIsTapped() async throws {
        let icon = pngIcon(width: 60, height: 60)
        let messenger = RecordingMessenger()
        // MapKit draws the southern pin on top, though it is added first.
        let (host, window) = try await shownMap(messenger, [
            titledAnnotation("south", icon: icon, latitude: 1, longitude: 1, consumesTaps: true),
            titledAnnotation("north", icon: icon, latitude: 1.4, longitude: 1, consumesTaps: true),
        ])
        let south = try await shownView(host, try XCTUnwrap(host.annotationsById["south"]))

        try click(window, count: 1, at: centre(south))
        try await waitForMapKitsSelection()

        XCTAssertEqual(pinEvents(messenger), ["onAnnotationTap south"])
    }

    func testAClickOnAConsumingPinLeavesTheSelectedOneSelected() async throws {
        let messenger = RecordingMessenger()
        let (host, window) = try await shownMap(messenger, [
            tapPin,
            titledAnnotation("open", title: "O", icon: pngIcon(width: 40, height: 40), latitude: -3, longitude: 3),
        ])
        XCTAssertTrue(try host.selectAnnotation(annotationId: "open"))
        try await Task.sleep(for: .milliseconds(500))
        let pin = try await shownView(host, try XCTUnwrap(host.annotationsById["tap"]))

        try click(window, count: 1, at: centre(pin))
        try await waitForMapKitsSelection()

        XCTAssertEqual(pinEvents(messenger), ["onAnnotationSelect open", "onAnnotationTap tap"])
        XCTAssertTrue(try host.isAnnotationSelected(annotationId: "open"))
    }

    func testAClickOnASelectedConsumingPinIsStillATap() async throws {
        let messenger = RecordingMessenger()
        let (host, window) = try await shownMap(
            messenger, [tapPin])
        XCTAssertTrue(try host.selectAnnotation(annotationId: "tap"))
        try await Task.sleep(for: .milliseconds(500))
        let pin = try await shownView(host, try XCTUnwrap(host.annotationsById["tap"]))

        try click(window, count: 1, at: centre(pin))
        try await waitForMapKitsSelection()

        XCTAssertEqual(pinEvents(messenger), ["onAnnotationSelect tap", "onAnnotationTap tap"])
        XCTAssertTrue(try host.isAnnotationSelected(annotationId: "tap"))
    }

    func testADoubleClickOnAConsumingPinIsTwoTapsAndNoZoom() async throws {
        let messenger = RecordingMessenger()
        let (host, window) = try await shownMap(
            messenger, [tapPin])
        let pin = try await shownView(host, try XCTUnwrap(host.annotationsById["tap"]))
        let before = host.mapView.camera.centerCoordinateDistance

        try click(window, count: 1, at: centre(pin))
        try click(window, count: 2, at: centre(pin))
        try await waitForMapKitsSelection()
        try await Task.sleep(for: .seconds(1))

        XCTAssertEqual(pinEvents(messenger), ["onAnnotationTap tap", "onAnnotationTap tap"])
        XCTAssertEqual(host.mapView.camera.centerCoordinateDistance, before, accuracy: before * 0.001)
    }

    func testAClickOnAClusterReportsItsMembersAtOnce() async throws {
        let messenger = RecordingMessenger()
        let (host, window) = try await shownMap(
            messenger, (0..<3).map { titledAnnotation("m\($0)", latitude: 1, longitude: 1 + Double($0) * 0.01, cluster: "c") },
            clustersConsumeTaps: true)
        var cluster: MKAnnotationView?
        // A marker has no size until MapKit has downloaded its artwork.
        for _ in 0..<600 where cluster == nil {
            try await Task.sleep(for: .milliseconds(100))
            cluster = TouchHandler.annotationViews(in: host.mapView)
                .first { $0.annotation is MKClusterAnnotation && !$0.bounds.isEmpty }
        }
        let view = try XCTUnwrap(cluster, "MapKit drew no cluster")
        let members = try XCTUnwrap(view.annotation as? MKClusterAnnotation).memberAnnotations
            .compactMap { ($0 as? FlutterAnnotation)?.id }

        try click(window, count: 1, at: centre(view))
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(messenger.sent("onClusterTap"), 1)

        try await waitForMapKitsSelection()
        XCTAssertEqual(messenger.sent("onClusterTap"), 1)
        XCTAssertGreaterThan(members.count, 1)
        let ids = try XCTUnwrap(messenger.args(of: "onClusterTap").first?.first as? [String])
        XCTAssertEqual(Set(ids), Set(members))
    }

    func testUndecodableImageBytesFailTheWholeUpdate() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        let broken = PlatformAnnotation(
            id: "broken", coordinate: PlatformCoordinate(latitude: 0, longitude: 0),
            icon: PlatformAnnotationIcon(type: .image, imageBytes: [1, 2, 3]),
            calloutConsumesTapEvents: false, consumeTapEvents: false, isEnabled: true,
            alpha: 1, anchorPointX: 0.5, anchorPointY: 1,
            isDraggable: false, isHidden: false, zPriority: 500, collisionMode: .automatic)
        XCTAssertThrowsError(
            try host.updateAnnotations(toAdd: [annotation("ok"), broken], toChange: [], idsToRemove: [])
        ) { error in
            XCTAssertEqual((error as? MapKitHostError)?.code, "invalid-icon")
        }
        XCTAssertTrue(host.annotationsById.isEmpty)
        XCTAssertTrue(host.mapView.annotations.isEmpty)
    }

    func testUnknownSymbolFailsInsteadOfDrawingAPlainMarker() {
        XCTAssertThrowsError(try AnnotationIcon(fromPlatform: PlatformAnnotationIcon(
            type: .marker, glyphSystemImage: "no.such.symbol.xyz"))
        ) { error in
            XCTAssertEqual((error as? MapKitHostError)?.code, "invalid-icon")
        }
        XCTAssertNoThrow(try AnnotationIcon(fromPlatform: PlatformAnnotationIcon(
            type: .marker, glyphSystemImage: "cup.and.saucer.fill")))
    }

    func testOpenLookAroundIsUnsupportedOnMacOS() {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        let done = expectation(description: "look around")
        host.openLookAround(coordinate: PlatformCoordinate(latitude: 0, longitude: 0)) { result in
            switch result {
            case .success(let value): XCTFail("expected unsupported-platform, got \(value)")
            case .failure(let error): XCTAssertEqual((error as? MapKitHostError)?.code, "unsupported-platform")
            }
            done.fulfill()
        }
        wait(for: [done], timeout: 2)
    }

    func testRejectedZoomRangeThrowsAndLeavesTheMapUnchanged() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        try host.mapView.apply(configuration: configuration(scale: false))
        var invalid = configuration(scale: true)
        invalid.cameraZoomRange = PlatformCameraZoomRange(minCenterCoordinateDistance: 10, maxCenterCoordinateDistance: 5)
        XCTAssertThrowsError(try host.mapView.apply(configuration: invalid)) { error in
            XCTAssertEqual((error as? MapKitHostError)?.code, "invalid-argument")
        }
        XCTAssertFalse(host.mapView.showsScale)
    }

    func testRejectedCameraBoundaryThrows() {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        let before = host.mapView.cameraBoundary
        var invalid = configuration()
        invalid.cameraBoundary = PlatformCoordinateRegion(
            center: PlatformCoordinate(latitude: .nan, longitude: 0),
            span: PlatformCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1))
        XCTAssertThrowsError(try host.mapView.apply(configuration: invalid)) { error in
            XCTAssertEqual((error as? MapKitHostError)?.code, "invalid-argument")
        }
        XCTAssertTrue(host.mapView.cameraBoundary === before)
    }

    func testFollowWithHeadingIsUnsupportedOnMacOS() {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        XCTAssertThrowsError(try host.mapView.apply(configuration: configuration(tracking: .followWithHeading))) { error in
            XCTAssertEqual((error as? MapKitHostError)?.code, "unsupported-platform")
        }
        XCTAssertEqual(host.mapView.userTrackingMode, .none)
    }

    func testCameraAndRegionAreNilBeforeLayout() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        XCTAssertNil(try host.getCamera())
        XCTAssertNil(try host.getRegion())

        host.mapView.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        XCTAssertGreaterThan(try XCTUnwrap(try host.getCamera()).distance, 0)
        XCTAssertGreaterThan(try XCTUnwrap(try host.getRegion()).span.latitudeDelta, 0)
    }

    private func creationParams(center: PlatformCoordinate) -> PlatformMapViewCreationParams {
        PlatformMapViewCreationParams(
            initialCamera: PlatformMapCamera(centerCoordinate: center, distance: 500_000, heading: 0, pitch: 0),
            configuration: configuration(), annotations: [], polylines: [], polygons: [], circles: [])
    }

    private func layOut(_ host: MapKitViewHost) {
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        host.mapView.needsLayout = true
        host.mapView.layoutSubtreeIfNeeded()
    }

    func testInitialCameraAppliesAtFirstLayout() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        try host.initialize(params: creationParams(center: PlatformCoordinate(latitude: 10, longitude: 10)))

        layOut(host)

        let center = try XCTUnwrap(try host.getCamera()).centerCoordinate
        XCTAssertEqual(center.latitude, 10, accuracy: 0.01)
        XCTAssertEqual(center.longitude, 10, accuracy: 0.01)
    }

    func testCameraMovesBeforeFirstLayoutSurviveIt() throws {
        let target = PlatformCoordinate(latitude: 40, longitude: 20)
        let moves: [(String, (MapKitViewHost) throws -> Void)] = [
            ("setCamera", {
                try $0.setCamera(
                    camera: PlatformMapCamera(centerCoordinate: target, distance: 50_000, heading: 0, pitch: 0), animated: true)
            }),
            ("setRegion", {
                try $0.setRegion(
                    region: PlatformCoordinateRegion(
                        center: target, span: PlatformCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1)),
                    edgePadding: noPadding,
                    animated: true)
            }),
            ("setCenter", { try $0.setCenter(coordinate: target, animated: true) }),
        ]
        for (name, move) in moves {
            let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
            try host.initialize(params: creationParams(center: PlatformCoordinate(latitude: 10, longitude: 10)))
            try move(host)

            layOut(host)

            let center = try XCTUnwrap(try host.getCamera()).centerCoordinate
            XCTAssertEqual(center.latitude, 40, accuracy: 0.01, name)
            XCTAssertEqual(center.longitude, 20, accuracy: 0.01, name)
        }
    }

    func testSetCenterBeforeFirstLayoutKeepsTheInitialDistance() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        try host.initialize(params: creationParams(center: PlatformCoordinate(latitude: 10, longitude: 10)))
        try host.setCenter(coordinate: PlatformCoordinate(latitude: 40, longitude: 20), animated: false)

        layOut(host)

        XCTAssertEqual(try XCTUnwrap(try host.getCamera()).distance, 500_000, accuracy: 5_000)
    }

    func testCameraMoveBetweenResizeAndFirstLayoutWins() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        try host.initialize(params: creationParams(center: PlatformCoordinate(latitude: 10, longitude: 10)))
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        try host.setCamera(
            camera: PlatformMapCamera(
                centerCoordinate: PlatformCoordinate(latitude: 40, longitude: 20), distance: 50_000, heading: 0, pitch: 0),
            animated: false)

        layOut(host)

        let center = try XCTUnwrap(try host.getCamera()).centerCoordinate
        XCTAssertEqual(center.latitude, 40, accuracy: 0.01)
        XCTAssertEqual(center.longitude, 20, accuracy: 0.01)
    }

    func testCameraMovesWhileZeroSizedStayBoundedAndKeepTheirEffect() throws {
        let camera = PlatformMapCamera(
            centerCoordinate: PlatformCoordinate(latitude: 30, longitude: 30), distance: 80_000, heading: 0, pitch: 0)
        let region = PlatformCoordinateRegion(
            center: PlatformCoordinate(latitude: 35, longitude: 25), span: PlatformCoordinateSpan(latitudeDelta: 2, longitudeDelta: 2))
        func moves(_ host: MapKitViewHost) throws {
            for i in 0..<50 {
                try host.setCenter(coordinate: PlatformCoordinate(latitude: Double(i % 7), longitude: 1), animated: false)
                try host.setRegion(region: region, edgePadding: noPadding, animated: false)
                try host.setCamera(camera: camera, animated: false)
            }
            try host.setRegion(region: region, edgePadding: noPadding, animated: false)
            try host.setCenter(coordinate: PlatformCoordinate(latitude: 41, longitude: 21), animated: false)
        }
        let reference = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        layOut(reference)
        try moves(reference)
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        layOut(host)
        host.mapView.frame = .zero

        try moves(host)
        XCTAssertLessThanOrEqual(host.mapView.pendingMoves.count, 3)
        layOut(host)

        let want = try XCTUnwrap(try reference.getCamera())
        let got = try XCTUnwrap(try host.getCamera())
        XCTAssertEqual(got.centerCoordinate.latitude, 41, accuracy: 0.01)
        XCTAssertEqual(got.centerCoordinate.longitude, 21, accuracy: 0.01)
        XCTAssertEqual(got.distance, want.distance, accuracy: want.distance * 0.01)
    }

    func testImageAnchorPointIsHonoredOnMacOS() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        func pin(_ anchorY: Double) -> PlatformAnnotation {
            PlatformAnnotation(
                id: "img", coordinate: PlatformCoordinate(latitude: 0, longitude: 0), icon: pngIcon(width: 20, height: 40),
                calloutConsumesTapEvents: false, consumeTapEvents: false, isEnabled: true,
                alpha: 1, anchorPointX: 0.5, anchorPointY: anchorY,
                isDraggable: false, isHidden: false, zPriority: 500, collisionMode: .automatic)
        }
        try host.updateAnnotations(toAdd: [pin(1)], toChange: [], idsToRemove: [])
        let bottomCenter = host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById["img"]))
        XCTAssertEqual(bottomCenter.centerOffset, CGPoint(x: 0, y: -20))

        try host.updateAnnotations(toAdd: [], toChange: [pin(0.5)], idsToRemove: [])
        let centered = host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById["img"]))
        XCTAssertEqual(centered.centerOffset, .zero)
    }

    func testUserTrackingModeChangeReachesDart() async {
        let messenger = RecordingMessenger()
        let host = MapKitViewHost(registrar: messenger, id: 0)
        let changed = messenger.expectation(for: "onUserTrackingModeChanged", in: self)

        host.mapView(host.mapView, didChange: .none, animated: true)

        await fulfillment(of: [changed], timeout: 2)
        XCTAssertEqual(
            messenger.args(of: "onUserTrackingModeChanged").first?.first as? PlatformUserTrackingMode, PlatformUserTrackingMode.none)
    }

    func testUnavailablePointOfInterestCategoryThrowsInsteadOfDropping() throws {
        let filter = PlatformPointOfInterestFilter(mode: .including, categories: [.castle])
        XCTAssertThrowsError(try FlutterMapView.poiFilter(from: filter, category: { _ in nil })) { error in
            XCTAssertEqual((error as? MapKitHostError)?.code, "unavailable-poi-category")
        }
        XCTAssertNotNil(try FlutterMapView.poiFilter(from: filter))
    }
}

@MainActor
final class SnapshotCompositingTests: XCTestCase {
    /// A 400×400 pt map over open ocean at 0°,0° with a red image pin centred
    /// at 0.25°N 0.25°W (upper-left quadrant) and a green polygon around
    /// 0.2°S 0.2°E (lower-right quadrant).
    private func compositingHost() throws -> MapKitViewHost {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        host.mapView.setRegion(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1)), animated: false)
        try host.updateAnnotations(toAdd: [PlatformAnnotation(
            id: "pin", coordinate: PlatformCoordinate(latitude: 0.25, longitude: -0.25),
            icon: pngIcon(width: 30, height: 30), calloutConsumesTapEvents: false, consumeTapEvents: false, isEnabled: true,
            alpha: 1,
            anchorPointX: 0.5, anchorPointY: 0.5, isDraggable: false, isHidden: false, zPriority: 500, collisionMode: .automatic)],
            toChange: [], idsToRemove: [])
        try host.updatePolygons(toAdd: [PlatformPolygon(
            id: "square",
            coordinates: [
                PlatformCoordinate(latitude: -0.1, longitude: 0.1),
                PlatformCoordinate(latitude: -0.1, longitude: 0.3),
                PlatformCoordinate(latitude: -0.3, longitude: 0.3),
                PlatformCoordinate(latitude: -0.3, longitude: 0.1),
            ],
            interiorPolygons: [], fillColorArgb: 0xFF00_FF00, strokeColorArgb: 0xFF00_FF00, lineWidth: 1,
            zIndex: 0, isHidden: false, consumeTapEvents: false, level: .aboveRoads)],
            toChange: [], idsToRemove: [])
        return host
    }

    private func snapshot(_ host: MapKitViewHost, annotations: Bool, overlays: Bool) throws -> NSBitmapImageRep {
        let png = Data(try snapshotResult(host, annotations: annotations, overlays: overlays).get())
        return try XCTUnwrap(NSBitmapImageRep(data: png))
    }

    /// The pixel at `point` (in snapshot points, origin top-left) of `rep`.
    private func color(_ rep: NSBitmapImageRep, at point: CGPoint) throws -> NSColor {
        let scale = CGFloat(rep.pixelsWide) / 400
        let pixel = try XCTUnwrap(rep.colorAt(x: Int(point.x * scale), y: Int(point.y * scale)))
        return try XCTUnwrap(pixel.usingColorSpace(.sRGB))
    }

    private func isRed(_ c: NSColor) -> Bool { c.redComponent > 0.8 && c.greenComponent < 0.3 && c.blueComponent < 0.3 }
    private func isGreen(_ c: NSColor) -> Bool { c.greenComponent > 0.8 && c.redComponent < 0.3 && c.blueComponent < 0.3 }

    func testMacOSSnapshotCompositesAnnotationsAndOverlays() throws {
        let host = try compositingHost()
        let pin = host.mapView.convert(CLLocationCoordinate2D(latitude: 0.25, longitude: -0.25), toPointTo: host.mapView)
        let square = host.mapView.convert(CLLocationCoordinate2D(latitude: -0.2, longitude: 0.2), toPointTo: host.mapView)
        // MKMapView on macOS is unflipped; snapshot pixels run top-down.
        let pinTop = CGPoint(x: pin.x, y: host.mapView.isFlipped ? pin.y : 400 - pin.y)
        let squareTop = CGPoint(x: square.x, y: host.mapView.isFlipped ? square.y : 400 - square.y)

        let rep = try snapshot(host, annotations: true, overlays: true)

        let pinColor = try color(rep, at: pinTop)
        let squareColor = try color(rep, at: squareTop)
        XCTAssertTrue(isRed(pinColor), "pin pixel at \(pinTop) is \(pinColor)")
        XCTAssertTrue(isGreen(squareColor), "polygon pixel at \(squareTop) is \(squareColor)")
        let mirrored = try color(rep, at: CGPoint(x: pinTop.x, y: 400 - pinTop.y))
        XCTAssertFalse(isRed(mirrored), "pin drawn upside down at \(400 - pinTop.y)")
    }

    func testMacOSSnapshotDrawsMarkerAnnotations() throws {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        host.mapView.setRegion(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1)), animated: false)
        try host.updateAnnotations(toAdd: [PlatformAnnotation(
            id: "marker", coordinate: PlatformCoordinate(latitude: 0.25, longitude: -0.25),
            icon: PlatformAnnotationIcon(type: .marker, markerTintArgb: 0xFFFF_0000), calloutConsumesTapEvents: false,
            consumeTapEvents: false,
            isEnabled: true,
            alpha: 1, anchorPointX: 0.5, anchorPointY: 1, isDraggable: false, isHidden: false, zPriority: 500, collisionMode: .automatic)],
            toChange: [], idsToRemove: [])
        let pin = host.mapView.convert(CLLocationCoordinate2D(latitude: 0.25, longitude: -0.25), toPointTo: host.mapView)
        let pinTop = CGPoint(x: pin.x, y: host.mapView.isFlipped ? pin.y : 400 - pin.y)

        let rep = try snapshot(host, annotations: true, overlays: false)

        var reddish = 0
        for dy in stride(from: -20, through: 20, by: 2) {
            for dx in stride(from: -20, through: 20, by: 2) {
                let c = try color(rep, at: CGPoint(x: pinTop.x + CGFloat(dx), y: pinTop.y + CGFloat(dy)))
                if c.redComponent > 0.7 && c.greenComponent < 0.4 && c.blueComponent < 0.4 { reddish += 1 }
            }
        }
        XCTAssertGreaterThan(reddish, 10, "red marker balloon pixels around \(pinTop)")
    }

    func testMacOSSnapshotDrawsAnnotationsAboveOverlays() throws {
        let host = try compositingHost()
        try host.updateAnnotations(toAdd: [PlatformAnnotation(
            id: "inside", coordinate: PlatformCoordinate(latitude: -0.2, longitude: 0.2),
            icon: pngIcon(width: 30, height: 30), calloutConsumesTapEvents: false, consumeTapEvents: false, isEnabled: true,
            alpha: 1,
            anchorPointX: 0.5, anchorPointY: 0.5, isDraggable: false, isHidden: false, zPriority: 500, collisionMode: .automatic)],
            toChange: [], idsToRemove: [])
        let inside = host.mapView.convert(CLLocationCoordinate2D(latitude: -0.2, longitude: 0.2), toPointTo: host.mapView)
        let insideTop = CGPoint(x: inside.x, y: host.mapView.isFlipped ? inside.y : 400 - inside.y)

        let rep = try snapshot(host, annotations: true, overlays: true)

        let c = try color(rep, at: insideTop)
        XCTAssertTrue(isRed(c), "pin inside the polygon is drawn under it: \(c)")
    }

    private func oceanHost() -> MapKitViewHost {
        let host = MapKitViewHost(registrar: RecordingMessenger(), id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        host.mapView.setRegion(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1)), animated: false)
        return host
    }

    private func topLeft(_ host: MapKitViewHost, _ latitude: Double, _ longitude: Double) -> CGPoint {
        let p = host.mapView.convert(CLLocationCoordinate2D(latitude: latitude, longitude: longitude), toPointTo: host.mapView)
        return CGPoint(x: p.x, y: host.mapView.isFlipped ? p.y : 400 - p.y)
    }

    private func isBlue(_ c: NSColor) -> Bool { c.blueComponent > 0.8 && c.redComponent < 0.3 && c.greenComponent < 0.3 }

    func testSnapshotDrawsGradientPolylinesWithTheirGradient() throws {
        let host = oceanHost()
        try host.updatePolylines(toAdd: [PlatformPolyline(
            id: "route",
            coordinates: [PlatformCoordinate(latitude: 0, longitude: -0.4), PlatformCoordinate(latitude: 0, longitude: 0.4)],
            strokeColorArgb: 0xFF00_FF00, lineWidth: 12, lineCap: .butt, lineJoin: .round, isHidden: false,
            consumeTapEvents: false, isGeodesic: false, level: .aboveRoads, zIndex: 0,
            gradientColorsArgb: [0xFFFF_0000, 0xFF00_00FF])], toChange: [], idsToRemove: [])

        let rep = try snapshot(host, annotations: false, overlays: true)

        let start = try color(rep, at: topLeft(host, 0, -0.38))
        let end = try color(rep, at: topLeft(host, 0, 0.38))
        let middle = try color(rep, at: topLeft(host, 0, 0))
        XCTAssertTrue(isRed(start), "gradient start is \(start)")
        XCTAssertTrue(isBlue(end), "gradient end is \(end)")
        XCTAssertFalse(isGreen(middle), "gradient line drawn in its plain stroke color: \(middle)")
        XCTAssertGreaterThan(middle.redComponent, 0.3, "middle \(middle)")
        XCTAssertGreaterThan(middle.blueComponent, 0.3, "middle \(middle)")
    }

    func testSnapshotPaintsSharpMiterJoinTipsOfGradientPolylines() throws {
        let host = oceanHost()
        try host.updatePolylines(toAdd: [PlatformPolyline(
            id: "spike",
            coordinates: [
                PlatformCoordinate(latitude: 0.3, longitude: -0.08), PlatformCoordinate(latitude: -0.3, longitude: 0),
                PlatformCoordinate(latitude: 0.3, longitude: 0.08),
            ],
            strokeColorArgb: 0xFF00_FF00, lineWidth: 12, lineCap: .butt, lineJoin: .miter, isHidden: false,
            consumeTapEvents: false, isGeodesic: false, level: .aboveRoads, zIndex: 0,
            gradientColorsArgb: [0xFFFF_0000, 0xFF00_00FF])], toChange: [], idsToRemove: [])
        let joint = topLeft(host, -0.3, 0)

        let rep = try snapshot(host, annotations: false, overlays: true)

        // The miter tip reaches 6 / sin(7.6°) ≈ 45 pt below the joint; the segment strokes end ~13 pt below it.
        let tip = try color(rep, at: CGPoint(x: joint.x, y: joint.y + 30))
        XCTAssertGreaterThan(tip.redComponent, 0.3, "miter tip \(tip)")
        XCTAssertGreaterThan(tip.blueComponent, 0.3, "miter tip \(tip)")
        XCTAssertLessThan(tip.greenComponent, 0.3, "miter tip left unpainted: \(tip)")
    }

    func testSnapshotLeavesPolygonHolesOpen() throws {
        let host = oceanHost()
        try host.updatePolygons(toAdd: [PlatformPolygon(
            id: "donut",
            coordinates: [
                PlatformCoordinate(latitude: 0.3, longitude: -0.3), PlatformCoordinate(latitude: 0.3, longitude: 0.3),
                PlatformCoordinate(latitude: -0.3, longitude: 0.3), PlatformCoordinate(latitude: -0.3, longitude: -0.3),
            ],
            interiorPolygons: [[
                PlatformCoordinate(latitude: 0.1, longitude: -0.1), PlatformCoordinate(latitude: 0.1, longitude: 0.1),
                PlatformCoordinate(latitude: -0.1, longitude: 0.1), PlatformCoordinate(latitude: -0.1, longitude: -0.1),
            ]],
            fillColorArgb: 0xFF00_FF00, strokeColorArgb: 0xFF00_FF00, lineWidth: 1,
            zIndex: 0, isHidden: false, consumeTapEvents: false, level: .aboveRoads)], toChange: [], idsToRemove: [])

        let rep = try snapshot(host, annotations: false, overlays: true)

        let ring = try color(rep, at: topLeft(host, 0.2, 0.2))
        let hole = try color(rep, at: topLeft(host, 0, 0))
        XCTAssertTrue(isGreen(ring), "polygon ring is \(ring)")
        XCTAssertFalse(isGreen(hole), "polygon hole is filled: \(hole)")
    }

    func testMacOSSnapshotLeavesThemOutWhenTurnedOff() throws {
        let host = try compositingHost()
        let pin = host.mapView.convert(CLLocationCoordinate2D(latitude: 0.25, longitude: -0.25), toPointTo: host.mapView)
        let square = host.mapView.convert(CLLocationCoordinate2D(latitude: -0.2, longitude: 0.2), toPointTo: host.mapView)
        let pinTop = CGPoint(x: pin.x, y: host.mapView.isFlipped ? pin.y : 400 - pin.y)
        let squareTop = CGPoint(x: square.x, y: host.mapView.isFlipped ? square.y : 400 - square.y)

        let rep = try snapshot(host, annotations: false, overlays: false)

        XCTAssertFalse(isRed(try color(rep, at: pinTop)))
        XCTAssertFalse(isGreen(try color(rep, at: squareTop)))
    }
}

/// A click recognizer pinned to one location, so tap routing runs without events.
final class FixedPointClick: NSClickGestureRecognizer {
    private let point: CGPoint

    init(at point: CGPoint) {
        self.point = point
        super.init(target: nil, action: nil)
    }

    required init?(coder: NSCoder) { nil }

    override func location(in view: NSView?) -> NSPoint { point }
}

final class CountingMapView: FlutterMapView {
    var trackingModeSets = 0
    override func setUserTrackingMode(_ mode: MKUserTrackingMode, animated: Bool) { trackingModeSets += 1 }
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

    func testMacOS27CategoriesMapToMapKitsRawValuesOnlyOnMacOS27() {
        for (wire, rawValue) in iOS27Categories {
            if #available(macOS 27.0, *) {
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
