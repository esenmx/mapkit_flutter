#if os(iOS)
import Flutter
import UIKit
#elseif os(macOS)
import FlutterMacOS
#endif
import ImageIO
import MapKit
import Network
import XCTest
@testable import mapkit_flutter

private final class NoopBinaryMessenger: NSObject, FlutterBinaryMessenger {
    func send(onChannel channel: String, message: Data?) {}
    func send(onChannel channel: String, message: Data?, binaryReply callback: FlutterBinaryReply?) {}
    func setMessageHandlerOnChannel(
        _ channel: String,
        binaryMessageHandler handler: FlutterBinaryMessageHandler?
    ) -> FlutterBinaryMessengerConnection { 0 }
    func cleanUpConnection(_ connection: FlutterBinaryMessengerConnection) {}
}

private final class NoopTextureRegistry: NSObject, FlutterTextureRegistry {
    func register(_ texture: FlutterTexture) -> Int64 { 0 }
    func textureFrameAvailable(_ textureId: Int64) {}
    func unregisterTexture(_ textureId: Int64) {}
}

/// Weak forwarding bridge registered with `MapKitFlutterApiRegistrar` so the
/// process-global registrar does not retain `NoopMessenger` and prevent its
/// `deinit` from unregistering the test entry.
private final class WeakFlutterApiBridge: NSObject, MapKitFlutterApiBridge {
    weak var target: NoopMessenger?

    func onCameraMoveStarted(error: MapKitHostError) { target?.record("onCameraMoveStarted", error: error) }
    func onCameraMove(pigeonVar_args: NSData, error: MapKitHostError) { target?.record("onCameraMove", error: error) }
    func onCameraIdle(error: MapKitHostError) { target?.record("onCameraIdle", error: error) }
    func onUserTrackingModeChanged(mode modeArg: Int64, error: MapKitHostError) {
        target?.record("onUserTrackingModeChanged", [PlatformUserTrackingMode(rawValue: Int(modeArg))], error: error)
    }
    func onAnnotationSelect(annotationId annotationIdArg: NSString, error: MapKitHostError) {
        target?.record("onAnnotationSelect", [annotationIdArg as String], error: error)
    }
    func onAnnotationDeselect(annotationId annotationIdArg: NSString, error: MapKitHostError) {
        target?.record("onAnnotationDeselect", [annotationIdArg as String], error: error)
    }
    func onAnnotationTap(annotationId annotationIdArg: NSString, error: MapKitHostError) {
        target?.record("onAnnotationTap", [annotationIdArg as String], error: error)
    }
    func onClusterTap(pigeonVar_args: NSData, error: MapKitHostError) {
        // The buffer is Flutter's standard message format; pigeon's own codec is private.
        let args = FlutterStandardMessageCodec.sharedInstance().decode(pigeonVar_args as Data) as? [Any]
        target?.record("onClusterTap", [args?.first as? [String]], error: error)
    }
    func onMapFeatureSelected(pigeonVar_args: NSData, error: MapKitHostError) {
        target?.record("onMapFeatureSelected", error: error)
    }
    func onAnnotationDragStart(
        annotationId annotationIdArg: NSString, pigeonVar_args: NSData, error: MapKitHostError
    ) {
        target?.record("onAnnotationDragStart", [annotationIdArg as String], error: error)
    }
    func onAnnotationDragEnd(
        annotationId annotationIdArg: NSString, pigeonVar_args: NSData, error: MapKitHostError
    ) {
        target?.record("onAnnotationDragEnd", [annotationIdArg as String], error: error)
    }
    func onCalloutTap(annotationId annotationIdArg: NSString, error: MapKitHostError) {
        target?.record("onCalloutTap", [annotationIdArg as String], error: error)
    }
    func onPolylineTap(polylineId polylineIdArg: NSString, error: MapKitHostError) {
        target?.record("onPolylineTap", [polylineIdArg as String], error: error)
    }
    func onPolygonTap(polygonId polygonIdArg: NSString, error: MapKitHostError) {
        target?.record("onPolygonTap", [polygonIdArg as String], error: error)
    }
    func onCircleTap(circleId circleIdArg: NSString, error: MapKitHostError) {
        target?.record("onCircleTap", [circleIdArg as String], error: error)
    }
    func onMapTap(pigeonVar_args: NSData, error: MapKitHostError) { target?.record("onMapTap", error: error) }
    func onMapLongPress(pigeonVar_args: NSData, error: MapKitHostError) {
        target?.record("onMapLongPress", error: error)
    }
    func onDidFailLoadingMap(error errorArg: NSString, error: MapKitHostError) {
        target?.record("onDidFailLoadingMap", [errorArg as String], error: error)
    }
    func onDidFailToLocateUser(error errorArg: NSString, error: MapKitHostError) {
        target?.record("onDidFailToLocateUser", [errorArg as String], error: error)
    }
}

/// Cross-platform `FlutterPluginRegistrar` test double that records every
/// host -> Dart FFI callback for its own unique `engineIdentifier`.
final class NoopMessenger: NSObject, FlutterPluginRegistrar {
    private static let idLock = NSLock()
    private static var nextEngineId: Int64 = 1000

    let engineIdentifier: Int64
    private let stubMessenger: FlutterBinaryMessenger = NoopBinaryMessenger()
    private let stubTextures: FlutterTextureRegistry = NoopTextureRegistry()
    private let bridge = WeakFlutterApiBridge()
    private let suffix: String
    private let failureCode: String?
    private let failureMessage: String?

    private(set) var sent: [(method: String, args: [Any?])] = []
    private var pending: [(method: String, expectation: XCTestExpectation)] = []

    init(id: Int64 = 0, failureCode: String? = nil, failureMessage: String? = nil) {
        Self.idLock.lock()
        let engineId = Self.nextEngineId
        Self.nextEngineId += 1
        Self.idLock.unlock()

        self.engineIdentifier = engineId
        self.suffix = "\(id)"
        self.failureCode = failureCode
        self.failureMessage = failureMessage
        super.init()
        bridge.target = self
        MapKitFlutterApiRegistrar.registerInstance(
            api: bridge, engineId: engineId, affinityKey: engineId, name: suffix)
    }

    deinit {
        MapKitFlutterApiRegistrar.unregisterInstance(api: bridge, name: suffix)
    }

    #if os(iOS)
    var viewController: UIViewController? { nil }
    func messenger() -> FlutterBinaryMessenger { stubMessenger }
    func textures() -> FlutterTextureRegistry { stubTextures }
    func register(_ factory: FlutterPlatformViewFactory, withId factoryId: String) {}
    func register(
        _ factory: FlutterPlatformViewFactory,
        withId factoryId: String,
        gestureRecognizersBlockingPolicy: FlutterPlatformViewGestureRecognizersBlockingPolicy
    ) {}
    func publish(_ value: NSObject) {}
    func addMethodCallDelegate(_ delegate: FlutterPlugin, channel: FlutterMethodChannel) {}
    func addApplicationDelegate(_ delegate: FlutterPlugin) {}
    func addSceneDelegate(_ delegate: FlutterSceneLifeCycleDelegate) {}
    func lookupKey(forAsset asset: String) -> String { asset }
    func lookupKey(forAsset asset: String, fromPackage package: String) -> String { asset }
    func valuePublished(byPlugin pluginKey: String) -> NSObject? { nil }
    #elseif os(macOS)
    var messenger: FlutterBinaryMessenger { stubMessenger }
    var textures: FlutterTextureRegistry { stubTextures }
    var view: NSView? { nil }
    var viewController: NSViewController? { nil }
    func addMethodCallDelegate(_ delegate: FlutterPlugin, channel: FlutterMethodChannel) {}
    func addApplicationDelegate(_ delegate: FlutterAppLifecycleDelegate) {}
    func register(_ factory: FlutterPlatformViewFactory, withId factoryId: String) {}
    func publish(_ value: NSObject) {}
    func valuePublished(byPlugin pluginKey: String) -> NSObject? { nil }
    func lookupKey(forAsset asset: String) -> String { asset }
    func lookupKey(forAsset asset: String, fromPackage package: String) -> String { asset }
    #endif

    func sent(_ method: String) -> Int {
        sent.filter { $0.method == method }.count
    }

    func args(of method: String) -> [[Any?]] {
        sent.filter { $0.method == method }.map(\.args)
    }

    func expectation(for method: String, in test: XCTestCase) -> XCTestExpectation {
        let expectation = test.expectation(description: method)
        expectation.assertForOverFulfill = false
        pending.append((method, expectation))
        return expectation
    }

    fileprivate func record(_ method: String, _ args: [Any?] = [], error: MapKitHostError) {
        if let failureCode {
            error.code = failureCode
            error.message = failureMessage
            return
        }
        sent.append((method, args))
        for entry in pending where entry.method == method {
            entry.expectation.fulfill()
        }
    }
}

typealias HandlerRetainingMessenger = NoopMessenger

private extension MKMapView {
    #if os(iOS)
    var isFlippedForTests: Bool { true }
    #elseif os(macOS)
    var isFlippedForTests: Bool { isFlipped }
    #endif
}

/// A real PNG (MapKit must decode it), `width`×`height` points at ratio 1.
func pngIcon(width: Int = 20, height: Int = 40) -> PlatformAnnotationIcon {
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
    context.fill([CGRect(x: 0, y: 0, width: width, height: height)])
    let png = NSMutableData()
    let destination = CGImageDestinationCreateWithData(png, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    CGImageDestinationFinalize(destination)
    return PlatformAnnotationIcon(type: .image, imageBytes: [UInt8](png as Data), imagePixelRatio: 1)
}

let noPadding = PlatformEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)

func titledAnnotation(
    _ id: String, title: String? = nil, subtitle: String? = nil, callout: Bool = false,
    icon: PlatformAnnotationIcon = PlatformAnnotationIcon(type: .marker), latitude: Double = 0, longitude: Double = 0,
    consumesTaps: Bool = false, enabled: Bool = true, draggable: Bool = false, alpha: Double = 1,
    zPriority: Double = 500, cluster: String? = nil, collisionMode: PlatformAnnotationViewCollisionMode = .automatic,
    displayPriority: Double? = nil, label: String? = nil
) -> PlatformAnnotation {
    PlatformAnnotation(
        id: id,
        coordinate: PlatformCoordinate(latitude: latitude, longitude: longitude),
        icon: icon,
        title: title,
        subtitle: subtitle,
        calloutConsumesTapEvents: callout,
        consumeTapEvents: consumesTaps,
        isEnabled: enabled,
        alpha: alpha,
        anchorPointX: 0.5,
        anchorPointY: 1,
        isDraggable: draggable,
        isHidden: false,
        zPriority: zPriority,
        clusteringIdentifier: cluster,
        collisionMode: collisionMode,
        displayPriority: displayPriority,
        spokenLabel: label
    )
}

func mapConfiguration(clustersConsumeTaps: Bool = false) -> PlatformMapConfiguration {
    PlatformMapConfiguration(
        kind: .standard, emphasisStyle: .standard, elevationStyle: .flat, showsTraffic: false, showsCompass: true,
        showsScale: false, showsUserLocation: false, showsUserTrackingButton: false, userTrackingMode: .none,
        insetsLayoutMarginsFromSafeArea: true, isRotateEnabled: true, isScrollEnabled: true, isZoomEnabled: true,
        isPitchEnabled: true, clusterConsumesTapEvents: clustersConsumeTaps, selectableMapFeatures: [])
}

/// How long a test waits for `takeSnapshot`. A harness bound, not a claim: almost
/// all of it is `MKMapSnapshotter` fetching the base map, which on an iOS 26.5
/// simulator took 11 s for a cold flat view and 40 s for a cold pitched one.
let snapshotWait: TimeInterval = 120

extension XCTestCase {
    /// Retries only when `MKMapSnapshotter` itself reports a MapKit server failure
    /// for the base map: a machine that hasn't drawn a map yet got nothing else
    /// for its first minute, 19 s or more per attempt. That is Apple's service,
    /// not anything these tests claim. Every other outcome comes back as it was.
    @MainActor
    func snapshotResult(
        _ host: MapKitViewHost, annotations: Bool = false, overlays: Bool = true
    ) -> Result<[UInt8], Error> {
        var result: Result<[UInt8], Error> = .failure(mapKitError(.snapshotFailed, "never finished"))
        for _ in 0..<6 {
            let done = expectation(description: "snapshot")
            host.takeSnapshot(options: PlatformSnapshotOptions(
                showsPointsOfInterest: false, showsAnnotations: annotations, showsOverlays: overlays)) {
                result = $0
                done.fulfill()
            }
            wait(for: [done], timeout: snapshotWait)
            guard case .failure(let error) = result,
                  (error as? MapKitHostError)?.message?.contains("MKErrorDomain") == true else { break }
        }
        return result
    }
}

/// Serves one solid PNG for any tile path and records what was asked for.
/// `hold()` keeps replies back until `release()`.
final class PngTileServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "png-tile-server")
    private let png: Data
    private var connections: [NWConnection] = []
    private var waiting: [NWConnection] = []
    private var held = false
    private var paths: [String] = []

    init(png: Data) throws {
        self.png = png
        listener = try NWListener(using: .tcp, on: .any)
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { return }
            connection.start(queue: self.queue)
            self.queue.async {
                self.connections.append(connection)
                connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, _, _ in
                    self.handle(data, on: connection)
                }
            }
        }
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.start(queue: queue)
        XCTAssertEqual(ready.wait(timeout: .now() + 10), .success)
    }

    var template: String { "http://127.0.0.1:\(listener.port?.rawValue ?? 0)/{z}/{x}/{y}.png" }

    /// The z of every tile requested so far.
    var requestedZooms: [Int] {
        queue.sync { paths.compactMap { Int($0.split(separator: "/").first ?? "") } }
    }

    func hold() { queue.sync { held = true } }

    func release() {
        queue.sync {
            held = false
            waiting.forEach(reply)
            waiting.removeAll()
        }
    }

    func stop() {
        listener.cancel()
        queue.sync {
            connections.forEach { $0.cancel() }
            connections.removeAll()
        }
    }

    private func handle(_ data: Data?, on connection: NWConnection) {
        let line = data.flatMap { String(data: $0, encoding: .utf8) }?.split(separator: "\r\n").first ?? ""
        let path = line.split(separator: " ").dropFirst().first?.dropFirst() ?? ""
        paths.append(String(path))
        if held {
            waiting.append(connection)
        } else {
            reply(connection)
        }
    }

    private func reply(_ connection: NWConnection) {
        let head = "HTTP/1.1 200 OK\r\nContent-Type: image/png\r\nContent-Length: \(png.count)\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(head.utf8) + png, isComplete: true, completion: .contentProcessed { _ in })
    }
}

/// Accepts tile connections and never answers them.
final class StalledTileServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "stalled-tile-server")
    private var connections: [NWConnection] = []

    init() throws {
        listener = try NWListener(using: .tcp, on: .any)
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { return }
            connection.start(queue: self.queue)
            self.queue.async { self.connections.append(connection) }
        }
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.start(queue: queue)
        XCTAssertEqual(ready.wait(timeout: .now() + 10), .success)
    }

    var template: String { "http://127.0.0.1:\(listener.port?.rawValue ?? 0)/{z}/{x}/{y}.png" }

    func stop() {
        listener.cancel()
        queue.sync {
            connections.forEach { $0.cancel() }
            connections.removeAll()
        }
    }
}

@MainActor
final class EventDeliveryTests: XCTestCase {
    private func failure(code: String, message: String?) async throws -> MapKitHostError {
        let original = EventDeliveryFailure.report
        defer { EventDeliveryFailure.report = original }
        var reported: Error?
        let delivered = expectation(description: "failure reported")
        EventDeliveryFailure.report = {
            reported = $0
            delivered.fulfill()
        }

        let registrar = NoopMessenger(id: 0, failureCode: code, failureMessage: message)
        let sender = FlutterEventSender(registrar: registrar, name: "0")
        sender.send { try $0.onCameraIdle() }

        await fulfillment(of: [delivered], timeout: 2)
        return try XCTUnwrap(reported as? MapKitHostError)
    }

    func testAnErrorReplyIsReportedNotDropped() async throws {
        let error = try await failure(code: "wire-failure", message: "decoding failed")
        XCTAssertEqual(error.code, "wire-failure")
    }

    func testAChannelErrorIsReported() async throws {
        let error = try await failure(code: "channel-error", message: nil)
        XCTAssertEqual(error.code, "channel-error")
    }
}

@MainActor
final class HostLifetimeTests: XCTestCase {
    func testAHostNobodyDisposesReleasesItselfAndItsHandlers() throws {
        // Unique view id so pigeonResolveInstance's fallback to `list.last`
        // cannot return the iOS host app's own `id: 0` map view.
        let messenger = HandlerRetainingMessenger()
        let id = messenger.engineIdentifier
        let name = "\(id)"
        weak var released: MapKitViewHost?
        autoreleasepool {
            let host = MapKitViewHost(registrar: messenger, id: id)
            released = host
            XCTAssertNotNil(
                MapKitHostApiSetup.pigeonResolveInstance(
                    engineId: messenger.engineIdentifier, affinityKey: .min, name: name))
        }

        XCTAssertNil(released, "FFI tracker keeps the undisposed host alive")
        XCTAssertNil(
            MapKitHostApiSetup.pigeonResolveInstance(
                engineId: messenger.engineIdentifier, affinityKey: .min, name: name),
            "FFI registration outlived the host")
    }

    func testHandlersReachTheLiveHostUntilItIsDisposed() throws {
        let messenger = HandlerRetainingMessenger()
        let id = messenger.engineIdentifier
        let name = "\(id)"
        let host = MapKitViewHost(registrar: messenger, id: id)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 200, height: 200)

        let setup = try XCTUnwrap(
            MapKitHostApiSetup.pigeonResolveInstance(
                engineId: messenger.engineIdentifier, affinityKey: .min, name: name))
        let err = MapKitHostError()
        _ = setup.getCamera(wrappedError: err)
        XCTAssertNil(err.code)
        XCTAssertEqual(setup.selectAnnotation(annotationId: "missing", wrappedError: err)?.boolValue, false)
        XCTAssertNil(err.code)

        setup.dispose(wrappedError: err)
        XCTAssertNil(err.code)
        XCTAssertNil(
            MapKitHostApiSetup.pigeonResolveInstance(
                engineId: messenger.engineIdentifier, affinityKey: .min, name: name))
        XCTAssertNil(host.mapView.delegate)
    }

    #if os(iOS)
    func testDisposeDuringLookAroundFailsIt() throws {
        let host = MapKitViewHost(registrar: HandlerRetainingMessenger(), id: 0)
        var result: Result<Bool, Error>?
        host.openLookAround(coordinate: PlatformCoordinate(latitude: 37.3346, longitude: -122.0090)) {
            result = $0
        }

        // Without waiting for Apple's server, which can take a minute.
        try host.dispose()

        guard case .failure(let error as MapKitHostError) = result else {
            return XCTFail("expected look-around-failed, got \(String(describing: result))")
        }
        XCTAssertEqual(error.code, "look-around-failed")
        XCTAssertTrue(error.message?.contains("disposed") == true, "\(error)")
    }

    func testDisposeDuringLookAroundTransitionFailsIt() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        addTeardownBlock { @MainActor in window.isHidden = true }
        let host = MapKitViewHost(registrar: HandlerRetainingMessenger(), id: 0)
        let failed = expectation(description: "fails after transition")
        let vc = UIViewController()

        root.present(UIViewController(), animated: true)
        MapKitViewHost.present(vc, over: root, isDisposed: { [weak host] in host?.isDisposed ?? true }) { result in
            if case .failure(let error as MapKitHostError) = result,
               error.code == "look-around-failed",
               error.message?.contains("disposed") == true {
                failed.fulfill()
            } else {
                XCTFail("expected look-around-failed, got \(result)")
            }
        }
        try host.dispose()

        await fulfillment(of: [failed], timeout: 3)
        XCTAssertNil(vc.presentingViewController)
        root.dismiss(animated: false)
    }
    #endif
}

@MainActor
final class AnnotationUpdateTests: XCTestCase {
    func testChangingAnAnnotationNativeNeverAcceptedAddsIt() throws {
        let host = MapKitViewHost(registrar: HandlerRetainingMessenger(), id: 0)

        try host.updateAnnotations(toAdd: [], toChange: [titledAnnotation("a", title: "A")], idsToRemove: [])

        XCTAssertEqual(host.annotationsById["a"]?.title, "A")
        XCTAssertEqual(host.mapView.annotations.count, 1)
    }

    func testTitleAndSubtitleChangesAreObservableByMapKit() throws {
        let host = MapKitViewHost(registrar: HandlerRetainingMessenger(), id: 0)
        try host.updateAnnotations(
            toAdd: [titledAnnotation("a", title: "A", subtitle: "S")], toChange: [], idsToRemove: [])
        let annotation = try XCTUnwrap(host.annotationsById["a"])
        let title = XCTKVOExpectation(keyPath: "title", object: annotation)
        let subtitle = XCTKVOExpectation(keyPath: "subtitle", object: annotation)

        try host.updateAnnotations(
            toAdd: [], toChange: [titledAnnotation("a", title: "B", subtitle: "T")], idsToRemove: [])

        wait(for: [title, subtitle], timeout: 1)
    }
}

@MainActor
final class EdgePaddingTests: XCTestCase {
    private let padding = PlatformEdgeInsets(top: 100, left: 20, bottom: 300, right: 40)
    private let region = PlatformCoordinateRegion(
        center: PlatformCoordinate(latitude: 40, longitude: 20),
        span: PlatformCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1))

    private func layOut(_ host: MapKitViewHost, width: CGFloat = 400, height: CGFloat = 800) {
        host.mapView.frame = CGRect(x: 0, y: 0, width: width, height: height)
        #if os(iOS)
        host.mapView.layoutIfNeeded()
        #elseif os(macOS)
        host.mapView.needsLayout = true
        host.mapView.layoutSubtreeIfNeeded()
        #endif
    }

    private func host(laidOut: Bool = true) -> MapKitViewHost {
        let host = MapKitViewHost(registrar: NoopMessenger(), id: 0)
        if laidOut { layOut(host) }
        return host
    }

    /// `latitude`, `longitude` in points from the map's top left corner.
    private func point(_ map: MKMapView, _ latitude: Double, _ longitude: Double) -> CGPoint {
        let p = map.convert(CLLocationCoordinate2D(latitude: latitude, longitude: longitude), toPointTo: map)
        return CGPoint(x: p.x, y: map.isFlippedForTests ? p.y : map.bounds.height - p.y)
    }

    /// The part of the map `padding` leaves, inside `layoutMargins` on iOS.
    private func free(_ map: MKMapView) -> CGRect {
        var area = CGRect(
            x: padding.left, y: padding.top,
            width: map.bounds.width - padding.left - padding.right,
            height: map.bounds.height - padding.top - padding.bottom)
        #if os(iOS)
        area = CGRect(
            x: area.minX + map.layoutMargins.left, y: area.minY + map.layoutMargins.top,
            width: area.width - map.layoutMargins.left - map.layoutMargins.right,
            height: area.height - map.layoutMargins.top - map.layoutMargins.bottom)
        #endif
        return area
    }

    private func assertFits(_ host: MapKitViewHost, file: StaticString = #filePath, line: UInt = #line) {
        let map = host.mapView
        let free = free(map)
        let topLeft = point(map, region.center.latitude + 0.05, region.center.longitude - 0.05)
        let bottomRight = point(map, region.center.latitude - 0.05, region.center.longitude + 0.05)
        let shown = CGRect(
            x: topLeft.x, y: topLeft.y, width: bottomRight.x - topLeft.x, height: bottomRight.y - topLeft.y)
        XCTAssertTrue(free.insetBy(dx: -1, dy: -1).contains(shown), "\(shown) in \(free)", file: file, line: line)
        let filled = max(shown.width / free.width, shown.height / free.height)
        XCTAssertEqual(filled, 1, accuracy: 0.03, "\(shown) in \(free)", file: file, line: line)
    }

    private func assertSameCamera(
        _ a: MKMapCamera, _ b: MKMapCamera, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(a.centerCoordinate.latitude, b.centerCoordinate.latitude, accuracy: 1e-6, file: file, line: line)
        XCTAssertEqual(a.centerCoordinate.longitude, b.centerCoordinate.longitude, accuracy: 1e-6, file: file, line: line)
        XCTAssertEqual(
            a.centerCoordinateDistance, b.centerCoordinateDistance,
            accuracy: b.centerCoordinateDistance * 1e-4, file: file, line: line)
    }

    func testThePaddedRegionFitsTheFreePart() throws {
        let host = host()
        #if os(iOS)
        host.mapView.insetsLayoutMarginsFromSafeArea = false
        for margins in [UIEdgeInsets.zero, UIEdgeInsets(top: 30, left: 10, bottom: 50, right: 20)] {
            host.mapView.layoutMargins = margins
            try host.setRegion(region: region, edgePadding: padding, animated: false)
            assertFits(host)
        }
        #elseif os(macOS)
        try host.setRegion(region: region, edgePadding: padding, animated: false)
        assertFits(host)
        #endif
    }

    func testZeroPaddingIsMapKitsSetRegion() throws {
        let host = host()
        let plain = self.host()
        plain.mapView.setRegion(region.mkRegion, animated: false)

        try host.setRegion(region: region, edgePadding: noPadding, animated: false)

        assertSameCamera(host.mapView.camera, plain.mapView.camera)
    }

    func testAPaddedRegionAcrossTheAntimeridianKeepsItsCentre() throws {
        let host = host()
        try host.setRegion(
            region: PlatformCoordinateRegion(
                center: PlatformCoordinate(latitude: 0, longitude: 179.5),
                span: PlatformCoordinateSpan(latitudeDelta: 2, longitudeDelta: 2)),
            edgePadding: padding, animated: false)

        let centre = point(host.mapView, 0, 179.5)
        let free = free(host.mapView)
        XCTAssertEqual(centre.x, free.midX, accuracy: 1)
        XCTAssertEqual(centre.y, free.midY, accuracy: 1)
    }

    func testAPaddedMoveBeforeTheFirstLayoutWaitsForIt() throws {
        let host = host(laidOut: false)
        try host.setRegion(region: region, edgePadding: padding, animated: true)

        layOut(host)

        assertFits(host)
        XCTAssertEqual(host.mapView.pendingMoves.count, 0)
    }

    func testAPaddedMoveWaitsForALayoutWithRoom() throws {
        let host = host(laidOut: false)
        try host.setRegion(region: region, edgePadding: padding, animated: false)

        layOut(host, width: 100, height: 100)
        XCTAssertEqual(host.mapView.pendingMoves.count, 1)
        layOut(host)

        assertFits(host)
        XCTAssertEqual(host.mapView.pendingMoves.count, 0)
    }

    func testASetCameraReplacesAWaitingPaddedMove() throws {
        let host = host(laidOut: false)
        try host.setRegion(region: region, edgePadding: padding, animated: false)
        layOut(host, width: 100, height: 100)
        let camera = PlatformMapCamera(
            centerCoordinate: PlatformCoordinate(latitude: 10, longitude: 10), distance: 50_000, heading: 0, pitch: 0)

        try host.setCamera(camera: camera, animated: false)
        XCTAssertEqual(host.mapView.pendingMoves.count, 0, "a replay would undo the user's next pan")
        layOut(host)

        XCTAssertEqual(host.mapView.camera.centerCoordinate.latitude, 10, accuracy: 0.01)
        XCTAssertEqual(host.mapView.camera.centerCoordinate.longitude, 10, accuracy: 0.01)
    }

    func testASetCenterWaitsBehindAPaddedMove() throws {
        let reference = host()
        try reference.setRegion(region: region, edgePadding: padding, animated: false)
        let host = host(laidOut: false)
        try host.setRegion(region: region, edgePadding: padding, animated: false)
        layOut(host, width: 100, height: 100)

        try host.setCenter(coordinate: PlatformCoordinate(latitude: 41, longitude: 21), animated: false)
        XCTAssertEqual(host.mapView.pendingMoves.count, 2)
        layOut(host)

        let camera = host.mapView.camera
        XCTAssertEqual(camera.centerCoordinate.latitude, 41, accuracy: 0.01)
        XCTAssertEqual(camera.centerCoordinate.longitude, 21, accuracy: 0.01)
        let distance = reference.mapView.camera.centerCoordinateDistance
        XCTAssertEqual(camera.centerCoordinateDistance, distance, accuracy: distance * 0.05)
        XCTAssertEqual(host.mapView.pendingMoves.count, 0)
    }

    func testPaddingLargerThanTheMapThrowsAndMovesNothing() throws {
        let host = host()
        try host.setRegion(region: region, edgePadding: noPadding, animated: false)
        let before = try XCTUnwrap(host.mapView.camera.copy() as? MKMapCamera)
        let elsewhere = PlatformCoordinateRegion(
            center: PlatformCoordinate(latitude: 0, longitude: 0), span: region.span)

        for padding in [
            PlatformEdgeInsets(top: 500, left: 0, bottom: 300, right: 0),
            PlatformEdgeInsets(top: 0, left: 200, bottom: 0, right: 200),
        ] {
            XCTAssertThrowsError(try host.setRegion(region: elsewhere, edgePadding: padding, animated: false)) {
                XCTAssertEqual(($0 as? MapKitHostError)?.code, "invalid-argument")
            }
        }

        assertSameCamera(host.mapView.camera, before)
        XCTAssertEqual(host.mapView.pendingMoves.count, 0)
    }

    /// MapKit's own `setRegion` turns the map north up and flat; so does a padded one.
    func testAPaddedMoveResetsHeadingAndPitchLikeAPlainOne() throws {
        for padding in [noPadding, padding] {
            let host = host()
            host.mapView.setCamera(
                MKMapCamera(
                    lookingAtCenter: CLLocationCoordinate2D(latitude: 40, longitude: 20), fromDistance: 20_000,
                    pitch: 30, heading: 45), animated: false)
            XCTAssertEqual(host.mapView.camera.heading, 45, accuracy: 0.1)
            XCTAssertEqual(host.mapView.camera.pitch, 30, accuracy: 0.1)

            try host.setRegion(region: region, edgePadding: padding, animated: false)

            XCTAssertEqual(host.mapView.camera.heading, 0, accuracy: 0.1)
            XCTAssertEqual(host.mapView.camera.pitch, 0, accuracy: 0.1)
        }
    }
}

@MainActor
final class PinPropertyTests: XCTestCase {
    private func label(_ view: MKAnnotationView) -> String? {
        #if os(iOS)
        return view.accessibilityLabel
        #elseif os(macOS)
        return view.accessibilityLabel()
        #endif
    }

    private func state(_ view: MKAnnotationView) -> [String] {
        ["\(view.displayPriority.rawValue)", "\(view.collisionMode.rawValue)", "\(view.isEnabled)", label(view) ?? "nil"]
    }

    /// An image pin and a marker, each with the view MapKit makes for that kind.
    private var kinds: [(icon: PlatformAnnotationIcon, fresh: MKAnnotationView)] {
        [
            (pngIcon(width: 20, height: 20), MKAnnotationView(annotation: nil, reuseIdentifier: nil)),
            (PlatformAnnotationIcon(type: .marker), MKMarkerAnnotationView(annotation: nil, reuseIdentifier: nil)),
        ]
    }

    private func host(_ pins: [PlatformAnnotation]) throws -> MapKitViewHost {
        let host = MapKitViewHost(registrar: NoopMessenger(), id: 0)
        try host.updateAnnotations(toAdd: pins, toChange: [], idsToRemove: [])
        return host
    }

    func testAPinWithoutValuesHasMapKitsDefaults() throws {
        for (icon, fresh) in kinds {
            let host = try host([titledAnnotation("a", icon: icon)])
            let view = host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById["a"]))

            XCTAssertEqual(view is MKMarkerAnnotationView, fresh is MKMarkerAnnotationView)
            XCTAssertEqual(view.displayPriority, fresh.displayPriority)
            XCTAssertEqual(view.collisionMode, fresh.collisionMode)
        }
    }

    /// The Dart docs say so: an image is never hidden, a marker may be.
    func testMapKitHidesMarkersBeforeImages() {
        XCTAssertEqual(CollisionDefaults.image.displayPriority, .required)
        XCTAssertLessThan(CollisionDefaults.marker.displayPriority.rawValue, MKFeatureDisplayPriority.required.rawValue)
    }

    func testAPinWithoutALabelKeepsMapKitsOwn() throws {
        for title in ["Title", nil] {
            for (icon, fresh) in kinds {
                let host = try host([titledAnnotation("a", title: title, icon: icon)])
                let annotation = try XCTUnwrap(host.annotationsById["a"])
                fresh.annotation = annotation
                let view = host.getAnnotationView(annotation: annotation)
                XCTAssertEqual(label(view), label(fresh), title ?? "no title")

                let labelled = try FlutterAnnotation(
                    fromPlatform: titledAnnotation("a", title: title, icon: icon, label: "Label"))
                host.applyViewState(labelled, to: view)
                XCTAssertEqual(label(view), "Label")
                host.applyViewState(annotation, to: view)
                XCTAssertEqual(label(view), label(fresh), title ?? "no title")
            }
        }
    }

    func testValuesReachTheViewAndDoNotOutliveThePin() throws {
        for (icon, _) in kinds {
            let host = try host([
                titledAnnotation(
                    "set", icon: icon, enabled: false, collisionMode: .none, displayPriority: 250, label: "Label"),
                titledAnnotation("plain", icon: icon),
            ])
            let plain = try XCTUnwrap(host.annotationsById["plain"])
            let untouched = state(host.getAnnotationView(annotation: plain))

            let view = host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById["set"]))
            XCTAssertEqual(view.displayPriority.rawValue, 250)
            XCTAssertEqual(view.collisionMode, MKAnnotationView.CollisionMode.none)
            XCTAssertEqual(label(view), "Label")
            XCTAssertFalse(view.isEnabled)

            // What reuse does: the same view, handed to another pin.
            host.applyViewState(plain, to: view)
            XCTAssertEqual(state(view), untouched)
        }
    }

    func testEveryCollisionModeReachesTheView() throws {
        let modes: [(PlatformAnnotationViewCollisionMode, MKAnnotationView.CollisionMode)] = [
            (.rectangle, .rectangle), (.circle, .circle), (.none, MKAnnotationView.CollisionMode.none),
        ]
        for (wire, mode) in modes {
            let host = try host([titledAnnotation("a", collisionMode: wire)])
            let view = host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById["a"]))
            XCTAssertEqual(view.collisionMode, mode)
        }
    }
}

/// MapKit's selection as the plugin's safety net for taps. The recognizers in
/// front of it are tested per platform: with real clicks on macOS; on iOS, where
/// a test can't produce touches, by what they accept and report.
@MainActor
final class AnnotationTapTests: XCTestCase {
    private func host(
        _ messenger: NoopMessenger, _ annotations: [PlatformAnnotation], clustersConsumeTaps: Bool = false
    ) throws -> MapKitViewHost {
        let host = MapKitViewHost(registrar: messenger, id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        try host.updateMapConfiguration(configuration: mapConfiguration(clustersConsumeTaps: clustersConsumeTaps))
        try host.updateAnnotations(toAdd: annotations, toChange: [], idsToRemove: [])
        return host
    }

    private func view(_ host: MapKitViewHost, _ id: String) throws -> MKAnnotationView {
        host.getAnnotationView(annotation: try XCTUnwrap(host.annotationsById[id]))
    }

    private func select(_ host: MapKitViewHost, _ view: MKAnnotationView) {
        host.mapView(host.mapView, didSelect: view)
    }

    private func settle() async throws { try await Task.sleep(for: .milliseconds(200)) }

    private func events(_ messenger: NoopMessenger) -> [String] {
        messenger.sent.map(\.method).filter { $0.hasPrefix("onAnnotation") || $0 == "onClusterTap" }
    }

    /// MapKit selects a view it has just made before `didSelect`, or some time after.
    func testADisabledPinStaysSelectableUntilMapKitHasSelectedItsView() async throws {
        for icon in [PlatformAnnotationIcon(type: .marker), pngIcon()] {
            let pin = titledAnnotation("a", title: "A", icon: icon, enabled: false)
            let host = try host(NoopMessenger(), [pin])
            let annotation = try XCTUnwrap(host.annotationsById["a"])
            XCTAssertFalse(try view(host, "a").isEnabled)

            XCTAssertTrue(try host.selectAnnotation(annotationId: "a"))
            let view = try view(host, "a")
            select(host, view)
            host.applyViewState(annotation, to: view)
            try await settle()
            XCTAssertTrue(view.isEnabled, "or MapKit drops the selection")

            view.setSelected(true, animated: false)
            try await settle()
            XCTAssertFalse(view.isEnabled)
        }
    }

    func testMapKitsSelectionOfAConsumingPinIsATap() async throws {
        let messenger = NoopMessenger()
        let host = try host(messenger, [titledAnnotation("a", title: "A", consumesTaps: true)])
        let view = try view(host, "a")

        // As MapKit does it: the pin is selected by the time the delegate hears of it.
        host.mapView.delegate = nil
        host.mapView.selectAnnotation(try XCTUnwrap(host.annotationsById["a"]), animated: false)
        host.mapView.delegate = host
        select(host, view)
        try await settle()

        XCTAssertEqual(events(messenger), ["onAnnotationTap"])
        XCTAssertEqual(messenger.args(of: "onAnnotationTap").first?.first as? String, "a")
        XCTAssertFalse(try host.isAnnotationSelected(annotationId: "a"))
        XCTAssertNil(host.currentlySelectedAnnotation)
        XCTAssertEqual(host.revertedSelections, [], "MapKit never reported the deselection")
    }

    func testAPinThatConsumesNothingIsSelected() async throws {
        let messenger = NoopMessenger()
        let host = try host(messenger, [titledAnnotation("a", title: "A")])

        select(host, try view(host, "a"))
        try await settle()

        XCTAssertEqual(events(messenger), ["onAnnotationSelect"])
        XCTAssertEqual(host.currentlySelectedAnnotation, "a")
    }

    func testSelectAnnotationSelectsAConsumingPin() async throws {
        let messenger = NoopMessenger()
        let host = try host(messenger, [titledAnnotation("a", title: "A", consumesTaps: true)])

        XCTAssertTrue(try host.selectAnnotation(annotationId: "a"))
        // MapKit reports a selection only for a pin with a view on screen.
        if host.programmaticSelections.contains("a") { select(host, try view(host, "a")) }
        try await settle()

        XCTAssertEqual(events(messenger), ["onAnnotationSelect"])
        XCTAssertTrue(try host.isAnnotationSelected(annotationId: "a"))

        XCTAssertTrue(try host.deselectAnnotation(annotationId: "a"))
        XCTAssertEqual(host.programmaticSelections, [])
        XCTAssertEqual(host.revertedSelections, [])
    }

    func testASelectAnnotationThatDidNotTakeLeavesTheNextTapATap() async throws {
        let messenger = NoopMessenger()
        let host = try host(messenger, [titledAnnotation("a", title: "A", consumesTaps: true)])
        let view = try view(host, "a")
        let annotation = try XCTUnwrap(host.annotationsById["a"])
        host.mapView.removeAnnotation(annotation)
        XCTAssertFalse(try host.selectAnnotation(annotationId: "a"))
        host.mapView.addAnnotation(annotation)

        select(host, view)
        try await settle()

        XCTAssertEqual(events(messenger), ["onAnnotationTap"])
    }

    func testRemovingAPinDropsItsMarks() throws {
        let host = try host(NoopMessenger(), [titledAnnotation("a", consumesTaps: true)])
        host.programmaticSelections = ["a"]
        host.revertedSelections = ["a"]

        try host.updateAnnotations(toAdd: [], toChange: [], idsToRemove: ["a"])

        XCTAssertEqual(host.programmaticSelections, [])
        XCTAssertEqual(host.revertedSelections, [])
    }

    func testConsumingFollowsAnInPlaceUpdate() throws {
        let host = try host(NoopMessenger(), [titledAnnotation("a")])
        let annotation = try XCTUnwrap(host.annotationsById["a"])
        XCTAssertFalse(host.consumesTap(annotation))

        try host.updateAnnotations(toAdd: [], toChange: [titledAnnotation("a", consumesTaps: true)], idsToRemove: [])

        XCTAssertIdentical(host.annotationsById["a"], annotation)
        XCTAssertTrue(host.consumesTap(annotation))
    }

    func testAClusterReportsItsMembersOnlyWhileTheSwitchIsOn() async throws {
        let messenger = NoopMessenger()
        let host = try host(
            messenger, [titledAnnotation("a", cluster: "c"), titledAnnotation("b", cluster: "c")],
            clustersConsumeTaps: true)
        let cluster = MKClusterAnnotation(memberAnnotations: Array(host.annotationsById.values))
        let view = MKMarkerAnnotationView(annotation: cluster, reuseIdentifier: nil)

        select(host, view)
        try await settle()

        XCTAssertEqual(events(messenger), ["onClusterTap"])
        let ids = try XCTUnwrap(messenger.args(of: "onClusterTap").first?.first as? [String])
        XCTAssertEqual(Set(ids), ["a", "b"])
        XCTAssertEqual(ids.count, 2)

        try host.updateMapConfiguration(configuration: mapConfiguration())
        select(host, view)
        try await settle()

        XCTAssertEqual(events(messenger), ["onClusterTap"])
    }
}

/// Solid-colour tiles on disk behind a `file://` template, so `MKTileOverlay.loadTile`
/// itself runs. All at z = 2: the row just north of the equator is y = 1, the
/// one south y = 2; x = 1 and 2 meet at the prime meridian, x = 3 and 0 at the
/// antimeridian. A 400×400 pt map spanning 1° asks for z = 9, so a `maximumZ` of
/// 2 upscales them and the quadrant colours land predictably around the crossing.
private struct TileFolder {
    let url: URL

    static let northWest: (UInt8, UInt8, UInt8) = (255, 0, 255)
    static let northEast: (UInt8, UInt8, UInt8) = (0, 255, 255)
    static let southWest: (UInt8, UInt8, UInt8) = (255, 255, 0)
    static let southEast: (UInt8, UInt8, UInt8) = (0, 120, 0)

    init(test: XCTestCase) throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("tiles-\(UUID().uuidString)")
        let folder = url
        test.addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        for (x, y, color) in [
            (1, 1, Self.northWest), (2, 1, Self.northEast), (1, 2, Self.southWest), (2, 2, Self.southEast),
            (3, 1, Self.northWest), (0, 1, Self.northEast), (3, 2, Self.southWest), (0, 2, Self.southEast),
        ] {
            try write(png(color), z: 2, x: x, y: y)
        }
    }

    var template: String { "file://\(url.path)/{z}/{x}/{y}.png" }

    /// One solid PNG for every tile: a file URL ignores its query, which still
    /// carries the tile path. No server, so nothing but the snapshot can fetch.
    func solidTemplate(_ color: (UInt8, UInt8, UInt8)) throws -> String {
        let file = url.appendingPathComponent("solid.png")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try png(color).write(to: file)
        return "file://\(file.path)?tile={z}/{x}/{y}"
    }

    func write(_ data: Data, z: Int, x: Int, y: Int) throws {
        let folder = url.appendingPathComponent("\(z)/\(x)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: folder.appendingPathComponent("\(y).png"))
    }

    func png(_ color: (UInt8, UInt8, UInt8)) throws -> Data {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 256, height: 256, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: CGFloat(color.0) / 255, green: CGFloat(color.1) / 255, blue: CGFloat(color.2) / 255, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
        let image = try XCTUnwrap(context.makeImage())
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    /// A single 256×256 tile whose four quadrants have distinct colors:
    /// top-left (NW), top-right (NE), bottom-left (SW), bottom-right (SE).
    func quadrantPng() throws -> Data {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 256, height: 256, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        for (rect, color) in [
            (CGRect(x: 0, y: 128, width: 128, height: 128), Self.northWest),
            (CGRect(x: 128, y: 128, width: 128, height: 128), Self.northEast),
            (CGRect(x: 0, y: 0, width: 128, height: 128), Self.southWest),
            (CGRect(x: 128, y: 0, width: 128, height: 128), Self.southEast),
        ] {
            context.setFillColor(
                red: CGFloat(color.0) / 255, green: CGFloat(color.1) / 255, blue: CGFloat(color.2) / 255, alpha: 1)
            context.fill(rect)
        }
        let image = try XCTUnwrap(context.makeImage())
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }
}

/// The decoded snapshot as sRGB RGBA bytes, top row first.
private struct SnapshotPixels {
    let bytes: [UInt8]
    let width: Int
    let height: Int

    init(png: Data) throws {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(png as CFData, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        width = image.width
        height = image.height
        var buffer = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let (w, h) = (image.width, image.height)
        let drawn = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(
                data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        XCTAssertTrue(drawn)
        bytes = buffer
    }

    /// RGBA at `point`, in points from the top-left of a 400 pt wide map.
    func rgba(at point: CGPoint) -> (r: Int, g: Int, b: Int, a: Int) {
        let scale = CGFloat(width) / 400
        return rgba(atPixel: CGPoint(x: point.x * scale, y: point.y * scale))
    }

    func rgba(atPixel pixel: CGPoint) -> (r: Int, g: Int, b: Int, a: Int) {
        let i = (Int(pixel.y) * width + Int(pixel.x)) * 4
        return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]), Int(bytes[i + 3]))
    }
}

@MainActor
final class SnapshotOverlayTests: XCTestCase {
    private func oceanHost(
        latitude: Double = 0, longitude: Double = 0, heading: Double? = nil
    ) -> MapKitViewHost {
        let host = MapKitViewHost(registrar: HandlerRetainingMessenger(), id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        host.mapView.setRegion(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
            span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1)), animated: false)
        if let heading {
            host.mapView.setCamera(MKMapCamera(
                lookingAtCenter: host.mapView.centerCoordinate, fromDistance: host.mapView.camera.centerCoordinateDistance,
                pitch: 0, heading: heading), animated: false)
        }
        return host
    }

    private func tiles(
        _ template: String, id: String = "tiles", minimumZ: Int64 = 0, maximumZ: Int64 = 2, tileSize: Int64 = 256,
        alpha: Double = 1, replaces: Bool = false, level: PlatformOverlayLevel = .aboveRoads
    ) -> PlatformTileOverlay {
        PlatformTileOverlay(
            id: id, urlTemplate: template, minimumZ: minimumZ, maximumZ: maximumZ, tileSize: tileSize,
            canReplaceMapContent: replaces, alpha: alpha, level: level)
    }

    private func greenCircle(_ id: String = "circle", radius: Double = 20_000, level: PlatformOverlayLevel = .aboveRoads) -> PlatformCircle {
        PlatformCircle(
            id: id, center: PlatformCoordinate(latitude: 0, longitude: 0), radius: radius,
            fillColorArgb: 0xFF00_FF00, strokeColorArgb: 0xFF00_FF00, lineWidth: 1, zIndex: 0,
            isHidden: false, consumeTapEvents: false, level: level)
    }

    private func snapshot(_ host: MapKitViewHost, overlays: Bool = true) throws -> SnapshotPixels {
        try SnapshotPixels(png: Data(try snapshotResult(host, overlays: overlays).get()))
    }

    /// Where `coordinate` lands, from the top-left of the map view.
    private func point(_ host: MapKitViewHost, _ latitude: Double, _ longitude: Double) -> CGPoint {
        let p = host.mapView.convert(
            CLLocationCoordinate2D(latitude: latitude, longitude: longitude), toPointTo: host.mapView)
        #if os(macOS)
        return CGPoint(x: p.x, y: host.mapView.isFlipped ? p.y : 400 - p.y)
        #else
        return p
        #endif
    }

    private func assertColor(
        _ pixel: (r: Int, g: Int, b: Int, a: Int), _ expected: (UInt8, UInt8, UInt8), _ what: String,
        tolerance: Int = 24, file: StaticString = #filePath, line: UInt = #line
    ) {
        let close = abs(pixel.r - Int(expected.0)) <= tolerance
            && abs(pixel.g - Int(expected.1)) <= tolerance
            && abs(pixel.b - Int(expected.2)) <= tolerance
        XCTAssertTrue(close, "\(what) is \(pixel), expected \(expected)", file: file, line: line)
    }

    private func assertFourQuadrants(_ host: MapKitViewHost, around lon: Double = 0, file: StaticString = #filePath, line: UInt = #line) throws {
        let shot = try snapshot(host)
        assertColor(shot.rgba(at: point(host, 0.2, lon - 0.2)), TileFolder.northWest, "north-west", file: file, line: line)
        assertColor(shot.rgba(at: point(host, 0.2, lon + 0.2)), TileFolder.northEast, "north-east", file: file, line: line)
        assertColor(shot.rgba(at: point(host, -0.2, lon - 0.2)), TileFolder.southWest, "south-west", file: file, line: line)
        assertColor(shot.rgba(at: point(host, -0.2, lon + 0.2)), TileFolder.southEast, "south-east", file: file, line: line)
    }

    func testTilesLandOnTheirCoordinates() throws {
        let host = oceanHost()
        try host.addTileOverlay(overlay: tiles(try TileFolder(test: self).template))

        try assertFourQuadrants(host)
    }

    func testTilesFollowARotatedCamera() throws {
        let host = oceanHost(heading: 90)
        try host.addTileOverlay(overlay: tiles(try TileFolder(test: self).template))

        try assertFourQuadrants(host)
    }

    func testTilesCrossTheAntimeridian() throws {
        let host = oceanHost(longitude: 180)
        try host.addTileOverlay(overlay: tiles(try TileFolder(test: self).template))

        try assertFourQuadrants(host, around: 180)
    }

    func testPitchedTilesCoverTheWholeViewOnTheirCoordinates() throws {
        for (distance, pitch, heading) in [(100_000.0, 30.0, 30.0), (1500, 60, 20), (500, 70, 200), (200, 89, 30), (200, 89, 225)] {
            let host = oceanHost()
            host.mapView.setCamera(MKMapCamera(
                lookingAtCenter: CLLocationCoordinate2D(latitude: 0, longitude: 0), fromDistance: distance,
                pitch: CGFloat(pitch), heading: heading), animated: false)
            XCTAssertGreaterThan(host.mapView.camera.pitch, 5, "this camera must really tilt")
            try host.addTileOverlay(overlay: tiles(try TileFolder(test: self).template))

            let shot = try snapshot(host)

            for row in 0...20 {
                for column in 0...20 {
                    let sample = CGPoint(x: min(399, column * 20), y: min(399, row * 20))
                    let live = CGPoint(x: sample.x, y: host.mapView.isFlippedForTests ? sample.y : 400 - sample.y)
                    let coordinate = host.mapView.convert(live, toCoordinateFrom: host.mapView)
                    let expected = coordinate.latitude >= 0
                        ? (coordinate.longitude < 0 ? TileFolder.northWest : TileFolder.northEast)
                        : (coordinate.longitude < 0 ? TileFolder.southWest : TileFolder.southEast)
                    // Skip the seams: which side a boundary pixel lands on is noise.
                    guard abs(coordinate.latitude) < 85,
                          abs(coordinate.latitude) > 0.002 * max(1, distance / 5000),
                          abs(coordinate.longitude) > 0.002 * max(1, distance / 5000) else { continue }
                    assertColor(
                        shot.rgba(at: sample), expected,
                        "pixel \(sample) of camera (\(distance) m, pitch \(pitch), heading \(heading)) at \(coordinate)")
                }
            }
        }
    }

    /// Exercises `TilePainter.draw`'s intra-tile UV math (`uAtSouthWest`,
    /// `vAtSouthWest`, `widthInTiles`, `heightInTiles`) using a single 4-quadrant
    /// tile covering the view, both flat and subdivided under a pitched camera.
    func testSingleTileQuadrantsLandOnTheirSubTileCoordinatesFlatAndPitched() throws {
        let folder = try TileFolder(test: self)
        let quad = try folder.quadrantPng()

        // Flat: only tile 8/128/128 exists on disk; the 0.6° view around its center lies wholly inside it.
        try folder.write(quad, z: 8, x: 128, y: 128)
        let flatSide = MKMapSize.world.width / Double(1 << 8)
        let flatTileRect = MKMapRect(x: 128 * flatSide, y: 128 * flatSide, width: flatSide, height: flatSide)
        let flatCenter = MKMapPoint(x: flatTileRect.midX, y: flatTileRect.midY).coordinate
        let flatHost = MapKitViewHost(registrar: HandlerRetainingMessenger(), id: 0)
        flatHost.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        flatHost.mapView.setRegion(MKCoordinateRegion(
            center: flatCenter, span: MKCoordinateSpan(latitudeDelta: 0.6, longitudeDelta: 0.6)), animated: false)
        try flatHost.addTileOverlay(overlay: tiles(folder.template, minimumZ: 8, maximumZ: 8))

        let flatShot = try snapshot(flatHost)
        assertColor(
            flatShot.rgba(at: point(flatHost, flatCenter.latitude + 0.15, flatCenter.longitude - 0.15)),
            TileFolder.northWest, "flat single-tile NW")
        assertColor(
            flatShot.rgba(at: point(flatHost, flatCenter.latitude + 0.15, flatCenter.longitude + 0.15)),
            TileFolder.northEast, "flat single-tile NE")
        assertColor(
            flatShot.rgba(at: point(flatHost, flatCenter.latitude - 0.15, flatCenter.longitude - 0.15)),
            TileFolder.southWest, "flat single-tile SW")
        assertColor(
            flatShot.rgba(at: point(flatHost, flatCenter.latitude - 0.15, flatCenter.longitude + 0.15)),
            TileFolder.southEast, "flat single-tile SE")

        // Pitched: only tile 12/2048/2048 exists on disk; pitch 60° subdivides it into perspective patches.
        try folder.write(quad, z: 12, x: 2048, y: 2048)
        let pitchedSide = MKMapSize.world.width / Double(1 << 12)
        let pitchedTileRect = MKMapRect(x: 2048 * pitchedSide, y: 2048 * pitchedSide, width: pitchedSide, height: pitchedSide)
        let pitchedCenter = MKMapPoint(x: pitchedTileRect.midX, y: pitchedTileRect.midY).coordinate
        let pitchedHost = MapKitViewHost(registrar: HandlerRetainingMessenger(), id: 0)
        pitchedHost.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        pitchedHost.mapView.setCamera(MKMapCamera(
            lookingAtCenter: pitchedCenter, fromDistance: 1500, pitch: 60, heading: 20), animated: false)
        try pitchedHost.addTileOverlay(overlay: tiles(folder.template, minimumZ: 12, maximumZ: 12))

        let pitchedShot = try snapshot(pitchedHost)
        var seenQuadrants = Set<String>()
        for row in 0...20 {
            for column in 0...20 {
                let sample = CGPoint(x: min(399, column * 20), y: min(399, row * 20))
                let live = CGPoint(x: sample.x, y: pitchedHost.mapView.isFlippedForTests ? sample.y : 400 - sample.y)
                let mapPoint = MKMapPoint(pitchedHost.mapView.convert(live, toCoordinateFrom: pitchedHost.mapView))
                let dx = mapPoint.x - pitchedTileRect.midX
                let dy = mapPoint.y - pitchedTileRect.midY
                guard abs(dx) > pitchedSide * 0.005, abs(dy) > pitchedSide * 0.005 else { continue }
                let (name, expected) = dy < 0
                    ? (dx < 0 ? ("NW", TileFolder.northWest) : ("NE", TileFolder.northEast))
                    : (dx < 0 ? ("SW", TileFolder.southWest) : ("SE", TileFolder.southEast))
                seenQuadrants.insert(name)
                assertColor(pitchedShot.rgba(at: sample), expected, "pitched single-tile \(name) at \(sample)")
            }
        }
        XCTAssertEqual(seenQuadrants, ["NW", "NE", "SW", "SE"])
    }

    func testPitchedSnapshotDrawsVectorOverlaysOnTheFarGround() throws {
        let host = oceanHost()
        host.mapView.setCamera(MKMapCamera(
            lookingAtCenter: CLLocationCoordinate2D(latitude: 0, longitude: 0), fromDistance: 500,
            pitch: 85, heading: 0), animated: false)
        let sample = CGPoint(x: 200, y: 10)
        let live = CGPoint(x: sample.x, y: host.mapView.isFlippedForTests ? sample.y : 400 - sample.y)
        let far = host.mapView.convert(live, toCoordinateFrom: host.mapView)
        try host.updatePolygons(
            toAdd: [PlatformPolygon(
                id: "far",
                coordinates: [
                    PlatformCoordinate(latitude: far.latitude - 0.0005, longitude: far.longitude - 0.0005),
                    PlatformCoordinate(latitude: far.latitude - 0.0005, longitude: far.longitude + 0.0005),
                    PlatformCoordinate(latitude: far.latitude + 0.0005, longitude: far.longitude + 0.0005),
                    PlatformCoordinate(latitude: far.latitude + 0.0005, longitude: far.longitude - 0.0005),
                ],
                interiorPolygons: [], fillColorArgb: 0xFF00_FF00, strokeColorArgb: 0xFF00_FF00, lineWidth: 1,
                zIndex: 0, isHidden: false, consumeTapEvents: false, level: .aboveRoads)],
            toChange: [], idsToRemove: [])
        let flatRect = try MapKitViewHost.makeSnapshotOptions(host.snapshotInput(PlatformSnapshotOptions(
            showsPointsOfInterest: false, showsAnnotations: false, showsOverlays: true))).mapRect
        let polygon = try XCTUnwrap(host.polygonsById["far"])
        XCTAssertFalse(polygon.boundingMapRect.intersects(flatRect), "must lie outside the flat snapshot mapRect")

        let shot = try snapshot(host)

        assertColor(shot.rgba(at: sample), (0, 255, 0), "far-ground polygon on a pitched snapshot")
    }

    func testAWorldViewStillDrawsItsTiles() throws {
        let folder = try TileFolder(test: self)
        for x in 0...1 {
            for y in 0...1 {
                try folder.write(try folder.png(TileFolder.northWest), z: 1, x: x, y: y)
            }
        }
        let host = MapKitViewHost(registrar: HandlerRetainingMessenger(), id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        host.mapView.setRegion(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            span: MKCoordinateSpan(latitudeDelta: 120, longitudeDelta: 200)), animated: false)
        try host.addTileOverlay(overlay: tiles(folder.template, maximumZ: 1))

        let shot = try snapshot(host)

        assertColor(shot.rgba(at: point(host, 0, 0)), TileFolder.northWest, "the map's centre")
        assertColor(shot.rgba(at: point(host, 20, 40)), TileFolder.northWest, "off centre")
    }

    func testTileAlphaBlendsOverTheBaseMap() throws {
        let host = oceanHost()
        // Blend over a known solid circle in the same snapshot rather than
        // comparing two MKMapSnapshotter calls: on headless macOS VMs, an
        // uncached base snapshot can render black on the first call and ocean
        // blue on the second.
        try host.updateCircles(toAdd: [greenCircle()], toChange: [], idsToRemove: [])
        try host.addTileOverlay(overlay: tiles(try TileFolder(test: self).template, alpha: 0.5))

        let blended = try snapshot(host).rgba(at: point(host, 0.05, -0.05))

        assertColor(blended, (127, 127, 127), "half-transparent magenta tile over green circle")
    }

    func testOverlaysDrawInTheirMapOrder() throws {
        let folder = try TileFolder(test: self)
        let center = point(oceanHost(), -0.05, -0.05)

        let tileThenCircle = oceanHost()
        try tileThenCircle.addTileOverlay(overlay: tiles(folder.template))
        try tileThenCircle.updateCircles(toAdd: [greenCircle()], toChange: [], idsToRemove: [])
        assertColor(try snapshot(tileThenCircle).rgba(at: center), (0, 255, 0), "circle added over a tile")

        let circleThenTile = oceanHost()
        try circleThenTile.updateCircles(toAdd: [greenCircle()], toChange: [], idsToRemove: [])
        try circleThenTile.addTileOverlay(overlay: tiles(folder.template))
        assertColor(try snapshot(circleThenTile).rgba(at: center), TileFolder.southWest, "tile added over a circle")

        let labelsOverRoads = oceanHost()
        try labelsOverRoads.addTileOverlay(overlay: tiles(folder.template, level: .aboveLabels))
        try labelsOverRoads.updateCircles(toAdd: [greenCircle()], toChange: [], idsToRemove: [])
        assertColor(
            try snapshot(labelsOverRoads).rgba(at: center), TileFolder.southWest, "aboveLabels tile over an aboveRoads circle")
    }

    func testCanReplaceMapContentDrawsNoBaseMapBeneath() throws {
        let folder = try TileFolder(test: self)
        let plain = oceanHost()
        try plain.addTileOverlay(overlay: tiles(folder.template, alpha: 0.5))
        XCTAssertEqual(try snapshot(plain).rgba(at: point(plain, 0.2, -0.2)).a, 255)

        let replacing = oceanHost()
        try replacing.addTileOverlay(overlay: tiles(folder.template, alpha: 0.5, replaces: true))
        let pixel = try snapshot(replacing).rgba(at: point(replacing, 0.2, -0.2))

        XCTAssertLessThan(abs(pixel.a - 128), 12, "base map shows beneath: \(pixel)")
    }

    /// The template can't load, so a fetch would fail the snapshot, and there is
    /// nothing to draw without one. The base map, which `canReplaceMapContent`
    /// would otherwise leave out, is still there: opaque.
    func testWithOverlaysOffTilesAreNeitherLoadedNorDrawn() throws {
        let host = oceanHost()
        try host.addTileOverlay(overlay: tiles("file:///no/such/tiles/{z}/{x}/{y}.png", replaces: true))

        let off = try snapshot(host, overlays: false).rgba(at: CGPoint(x: 200, y: 200))

        XCTAssertEqual(off.a, 255, "the base map is missing: \(off)")
    }

    /// The template can't load, so the snapshot succeeding proves nothing was
    /// fetched, and with nothing fetched nothing can be drawn.
    func testBelowMinimumZTheOverlayHasNothingToDraw() throws {
        let host = oceanHost()
        try host.addTileOverlay(overlay: tiles("file:///no/such/tiles/{z}/{x}/{y}.png", minimumZ: 15, maximumZ: 19))

        let above = try snapshot(host).rgba(at: CGPoint(x: 200, y: 200))

        XCTAssertEqual(above.a, 255, "the base map is missing: \(above)")
    }

    private func assertSnapshotFails(_ host: MapKitViewHost, mentioning id: String, file: StaticString = #filePath, line: UInt = #line) {
        switch snapshotResult(host) {
        case .success:
            XCTFail("a tile failure degraded into a successful snapshot", file: file, line: line)
        case .failure(let error as MapKitHostError):
            XCTAssertEqual(error.code, "snapshot-failed", file: file, line: line)
            XCTAssertTrue(error.message?.contains(id) == true, "\(error)", file: file, line: line)
        case .failure(let error):
            XCTFail("unexpected \(error)", file: file, line: line)
        }
    }

    func testAMissingTileFailsTheSnapshot() throws {
        let folder = try TileFolder(test: self)
        let host = oceanHost()
        try host.addTileOverlay(overlay: tiles(folder.url.appendingPathComponent("gone").absoluteString + "/{z}/{x}/{y}.png", id: "sparse"))

        assertSnapshotFails(host, mentioning: "sparse")
    }

    func testATileThatIsNotAnImageFailsTheSnapshot() throws {
        let folder = try TileFolder(test: self)
        try folder.write(Data("<html>404</html>".utf8), z: 2, x: 1, y: 1)
        let host = oceanHost()
        try host.addTileOverlay(overlay: tiles(folder.template, id: "broken"))

        assertSnapshotFails(host, mentioning: "broken")
    }

    func testATileViewCrossingTheAntimeridianStaysSmall() throws {
        for (longitude, distance) in [
            (-179.999, 2_000.0), (-179.99, 200_000), (-180, 2_000), (179.999, 2_000), (180, 2_000), (0, 2_000),
        ] {
            let host = MapKitViewHost(registrar: HandlerRetainingMessenger(), id: 0)
            host.mapView.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
            host.mapView.setCamera(MKMapCamera(
                lookingAtCenter: CLLocationCoordinate2D(latitude: 0, longitude: longitude), fromDistance: distance,
                pitch: 0, heading: 0), animated: false)
            let visible = host.mapView.visibleMapRect

            let coverage = host.tileViewport().coverage

            XCTAssertLessThan(
                coverage.width, visible.width * 1.5,
                "at longitude \(longitude): coverage \(coverage) for a view of \(visible)")
            XCTAssertLessThanOrEqual(try requests(host).count, 16, "at longitude \(longitude)")
        }
    }

    func testTilesLandJustEastOfTheAntimeridian() throws {
        let host = oceanHost(longitude: -179.99)
        try host.addTileOverlay(overlay: tiles(try TileFolder(test: self).template))

        try assertFourQuadrants(host, around: -179.99)
    }

    func testAViewNeedingTooManyTilesFailsInsteadOfFetchingThem() throws {
        let host = oceanHost()
        fetchOnly(tiles("file:///no/such/tiles/{z}/{x}/{y}.png", id: "tiny", maximumZ: 21, tileSize: 8), on: host)

        assertSnapshotFails(host, mentioning: "more than \(MapKitViewHost.tileLimit) tiles")
    }

    func testACameraMoveDuringTheSnapshotKeepsTheTilesOfTheSnapshottedView() throws {
        let host = oceanHost()
        try host.addTileOverlay(overlay: tiles(try TileFolder(test: self).template))
        let sample = point(host, 0.2, -0.2)
        // The base map is there before the camera moves: a retry afterwards
        // would show the moved view.
        _ = try snapshot(host)
        let done = expectation(description: "snapshot")
        var result: Result<[UInt8], Error>?
        host.takeSnapshot(options: PlatformSnapshotOptions(
            showsPointsOfInterest: false, showsAnnotations: false, showsOverlays: true)) {
            result = $0
            done.fulfill()
        }
        // Main-actor tasks run in order, so this lands while the first one
        // waits on the snapshotter.
        Task { @MainActor in
            host.mapView.setCenter(CLLocationCoordinate2D(latitude: 40, longitude: 100), animated: false)
        }
        wait(for: [done], timeout: snapshotWait)

        let shot = try SnapshotPixels(png: Data(try XCTUnwrap(result).get()))

        assertColor(shot.rgba(at: sample), TileFolder.northWest, "the snapshotted view's tile")
    }

    private func withTileDeadline(_ seconds: TimeInterval, _ body: () throws -> Void) rethrows {
        let original = MapKitViewHost.tileLoadDeadline
        MapKitViewHost.tileLoadDeadline = seconds
        defer { MapKitViewHost.tileLoadDeadline = original }
        try body()
    }

    func testAStalledTileFailsTheSnapshotAtTheDeadline() throws {
        let server = try StalledTileServer()
        defer { server.stop() }
        let host = oceanHost()
        try host.addTileOverlay(overlay: tiles(server.template, id: "stalled"))
        let start = Date()

        withTileDeadline(2) {
            assertSnapshotFails(host, mentioning: "stalled")
        }

        XCTAssertLessThan(Date().timeIntervalSince(start), 10)
    }

    /// Timed on the batch alone: the snapshot around it spends however long
    /// `MKMapSnapshotter` needs for the base map first.
    func testAFailedTileDoesNotWaitForTheOthers() async throws {
        let server = try StalledTileServer()
        defer { server.stop() }
        func request(_ template: String, id: String) -> TileRequest {
            TileRequest(
                overlay: FlutterTileOverlay(fromPlatform: tiles(template, id: id)),
                path: MKTileOverlayPath(x: 1, y: 1, z: 2, contentScaleFactor: 1),
                mapRect: MKMapRect(x: 0, y: 0, width: 1, height: 1))
        }
        let start = Date()

        do {
            _ = try await TileRequest.load(
                [request(server.template, id: "stalled"), request("file:///no/such/tiles/{z}/{x}/{y}.png", id: "missing")],
                deadline: 60)
            XCTFail("a missing tile must fail the batch")
        } catch {
            XCTAssertTrue((error as? MapKitHostError)?.message?.contains("missing") == true, "\(error)")
        }

        // Well under the 60-second deadline (proving cancellation), with room
        // for a loaded iOS Simulator VM.
        XCTAssertLessThan(Date().timeIntervalSince(start), 25, "it waited on the stalled tile")
    }

    func testEveryCameraMapKitReportsPassesThePitchCheck() throws {
        let host = oceanHost()
        for pitch in [0, 0.001, 1, 30, 45, 60, 75, 89.9] as [CGFloat] {
            for distance in [500.0, 5_000, 5_000_000] {
                host.mapView.setCamera(MKMapCamera(
                    lookingAtCenter: CLLocationCoordinate2D(latitude: 0, longitude: 0), fromDistance: distance,
                    pitch: pitch, heading: 123), animated: false)
                let reported = try XCTUnwrap(try host.getCamera()).pitch
                XCTAssertTrue(abs(reported) < 90, "pitch \(pitch) at \(distance) m reads back \(reported)")
            }
        }
    }

    func testInitializeWithoutACameraKeepsTheCamera() throws {
        let host = oceanHost()
        let center = PlatformCoordinate(latitude: 12, longitude: 34)
        try host.setCamera(
            camera: PlatformMapCamera(centerCoordinate: center, distance: 50_000, heading: 0, pitch: 0), animated: false)

        try host.initialize(params: PlatformMapViewCreationParams(
            configuration: try XCTUnwrap(minimalConfiguration()), annotations: [], polylines: [], polygons: [], circles: []))

        let camera = try XCTUnwrap(try host.getCamera())
        XCTAssertEqual(camera.centerCoordinate.latitude, 12, accuracy: 0.01)
        XCTAssertEqual(camera.centerCoordinate.longitude, 34, accuracy: 0.01)
    }

    private func minimalConfiguration() -> PlatformMapConfiguration {
        PlatformMapConfiguration(
            kind: .standard, emphasisStyle: .standard, elevationStyle: .flat, showsTraffic: false,
            showsCompass: true, showsScale: false, showsUserLocation: false, showsUserTrackingButton: false,
            userTrackingMode: .none, insetsLayoutMarginsFromSafeArea: true, isRotateEnabled: true,
            isScrollEnabled: true, isZoomEnabled: true, isPitchEnabled: true, clusterConsumesTapEvents: false,
            selectableMapFeatures: [])
    }

    private func tileViewportHost(
        width: CGFloat, height: CGFloat, distance: Double, heading: Double = 30, latitude: Double = 37.33,
        longitude: Double = -122
    ) -> MapKitViewHost {
        let host = MapKitViewHost(registrar: HandlerRetainingMessenger(), id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: width, height: height)
        host.mapView.setCamera(MKMapCamera(
            lookingAtCenter: CLLocationCoordinate2D(latitude: latitude, longitude: longitude), fromDistance: distance,
            pitch: 89, heading: heading), animated: false)
        return host
    }

    private func requests(_ host: MapKitViewHost, tileSize: Int64 = 256, maximumZ: Int64 = 21, minimumZ: Int64 = 0) throws -> [TileRequest] {
        try FlutterTileOverlay(fromPlatform: tiles(
            "https://tile.example.com/{z}/{x}/{y}.png", minimumZ: minimumZ, maximumZ: maximumZ, tileSize: tileSize)
        ).tileRequests(in: host.tileViewport(), contentScale: 1, limit: MapKitViewHost.tileLimit) {
            host.mapView.convert($0.coordinate, toPointTo: host.mapView)
        }
    }

    /// Adds the overlay to `host.mapView` after detaching its delegate, so
    /// `takeSnapshot` finds it in `mapView.overlays(in:)` without `MKMapView`
    /// creating a live renderer that would also ask its source for tiles.
    private func fetchOnly(_ overlay: PlatformTileOverlay, on host: MapKitViewHost) {
        host.mapView.delegate = nil
        try? host.addTileOverlay(overlay: overlay)
    }

    /// MapKit caps pitch by distance and view size; asking for 89 gets the cap.
    func testAViewAtThePitchCapNeedsFarFewerTilesThanTheLimit() throws {
        for (width, height) in [(390.0, 844.0), (820, 1180)] as [(CGFloat, CGFloat)] {
            let host = MapKitViewHost(registrar: HandlerRetainingMessenger(), id: 0)
            host.mapView.frame = CGRect(x: 0, y: 0, width: width, height: height)
            for distance in [100.0, 200, 300, 500] {
                for heading in [0.0, 30, 137] {
                    host.mapView.setCamera(MKMapCamera(
                        lookingAtCenter: CLLocationCoordinate2D(latitude: 37.33, longitude: -122), fromDistance: distance,
                        pitch: 89, heading: heading), animated: false)
                    XCTAssertGreaterThanOrEqual(host.mapView.camera.pitch, 69, "\(width)x\(height) at \(distance) m")

                    let found = try requests(host)

                    XCTAssertLessThanOrEqual(found.count, 256, "\(width)x\(height) at \(distance) m, heading \(heading)")
                    let (nearest, farthest) = (found.map(\.path.z).max() ?? 0, found.map(\.path.z).min() ?? 99)
                    XCTAssertGreaterThanOrEqual(nearest, 18, "the near ground needs full detail")
                    XCTAssertLessThanOrEqual(farthest, nearest - 3, "the far ground needs only coarser tiles")
                }
            }
        }
    }

    func testTheNearGroundOfASteepViewGetsTheZoomItsWidthCallsFor() throws {
        let found = try requests(tileViewportHost(width: 390, height: 844, distance: 200, heading: 0))

        XCTAssertEqual(found.map(\.path.z).max(), 21, "by area alone this ground goes a zoom softer")
    }

    func testAFlatViewAsksForTheZoomOfItsResolution() throws {
        let host = oceanHost()

        let found = try requests(host)

        XCTAssertEqual(Set(found.map(\.path.z)), [9], "400 pt over 1 degree is 144,000 pt around the world")
        XCTAssertLessThanOrEqual(found.count, 16)
    }

    func testASnapshotRequestsTheZoomOfItsResolution() throws {
        let server = try PngTileServer(png: try TileFolder(test: self).png(TileFolder.northWest))
        defer { server.stop() }
        let host = oceanHost()
        fetchOnly(tiles(server.template, maximumZ: 21), on: host)

        _ = try snapshot(host)

        XCTAssertEqual(Set(server.requestedZooms), [9])
        XCTAssertLessThanOrEqual(server.requestedZooms.count, 16)
    }

    func testASnapshotAtThePitchCapFetchesWhatItsTilesCallFor() throws {
        let server = try PngTileServer(png: try TileFolder(test: self).png(TileFolder.northWest))
        defer { server.stop() }
        let host = tileViewportHost(width: 390, height: 844, distance: 200)
        fetchOnly(tiles(server.template, maximumZ: 21), on: host)

        _ = try snapshot(host)

        XCTAssertLessThanOrEqual(server.requestedZooms.count, 256)
        XCTAssertLessThan(server.requestedZooms.min() ?? 99, 10, "the horizon needs only coarse tiles")
    }

    func testAViewNeedingTooManyTilesFailsBeforeBuildingThem() throws {
        let host = tileViewportHost(width: 820, height: 1180, distance: 300)
        let overlay = FlutterTileOverlay(fromPlatform: tiles(
            "https://tile.example.com/{z}/{x}/{y}.png", maximumZ: 21, tileSize: 1))
        var projections = 0

        XCTAssertThrowsError(try overlay.tileRequests(
            in: host.tileViewport(), contentScale: 1, limit: MapKitViewHost.tileLimit
        ) { point in
            projections += 1
            return host.mapView.convert(point.coordinate, toPointTo: host.mapView)
        }) { error in
            XCTAssertEqual((error as? MapKitHostError)?.code, "snapshot-failed")
        }

        XCTAssertLessThan(projections, 100_000, "it walked every tile before checking the limit")
    }

    func testTheLimitAllowsExactlyThatManyTiles() throws {
        let host = tileViewportHost(width: 390, height: 844, distance: 200)
        let overlay = FlutterTileOverlay(fromPlatform: tiles("https://tile.example.com/{z}/{x}/{y}.png", maximumZ: 21))
        let project: (MKMapPoint) -> CGPoint = { host.mapView.convert($0.coordinate, toPointTo: host.mapView) }
        let needed = try overlay.tileRequests(in: host.tileViewport(), contentScale: 1, limit: 1024, project: project).count

        XCTAssertEqual(
            try overlay.tileRequests(in: host.tileViewport(), contentScale: 1, limit: needed, project: project).count, needed)
        XCTAssertThrowsError(
            try overlay.tileRequests(in: host.tileViewport(), contentScale: 1, limit: needed - 1, project: project))
    }

    func testTheLimitCountsEveryOverlayTogether() throws {
        let host = tileViewportHost(width: 820, height: 1180, distance: 300)
        let template = "file:///no/such/tiles/{z}/{x}/{y}.png"
        let tileSize = try XCTUnwrap(([32, 48, 64, 96, 128] as [Int64]).first { size in
            guard let needed = try? requests(host, tileSize: size).count else { return false }
            return needed > MapKitViewHost.tileLimit / 2
        })
        XCTAssertNoThrow(try requests(host, tileSize: tileSize), "one overlay alone must fit")
        fetchOnly(tiles(template, id: "first", maximumZ: 21, tileSize: tileSize), on: host)
        fetchOnly(tiles(template, id: "second", maximumZ: 21, tileSize: tileSize), on: host)

        assertSnapshotFails(host, mentioning: "more than \(MapKitViewHost.tileLimit) tiles")
    }

    func testBelowMinimumZTheFarGroundGoesWithoutTiles() throws {
        let host = tileViewportHost(width: 390, height: 844, distance: 200)

        let found = try requests(host, minimumZ: 18)

        XCTAssertFalse(found.isEmpty)
        XCTAssertGreaterThanOrEqual(found.map(\.path.z).min() ?? 0, 18)
    }

    /// Points of the view showing ground the tile grid reaches, but not the tile.
    private func pointsWithoutTiles(_ shot: SnapshotPixels, _ host: MapKitViewHost, width: CGFloat, height: CGFloat) -> [CGPoint] {
        let pixelsPerPoint = CGFloat(shot.width) / width
        var missing: [CGPoint] = []
        for y in stride(from: 2, to: height - 1, by: 4) {
            for x in stride(from: 1, to: width - 1, by: 4) {
                let view = CGPoint(x: x, y: host.mapView.isFlippedForTests ? y : height - y)
                let coordinate = host.mapView.convert(view, toCoordinateFrom: host.mapView)
                guard abs(coordinate.latitude) < 85.04 else { continue }
                let pixel = shot.rgba(atPixel: CGPoint(x: x * pixelsPerPoint, y: y * pixelsPerPoint))
                if !(pixel.r > 200 && pixel.g < 60 && pixel.b > 200) {
                    missing.append(CGPoint(x: x, y: y))
                }
            }
        }
        return missing
    }

    private func assertSteepSnapshotHasNoHoles(
        width: CGFloat, height: CGFloat, latitude: Double, longitude: Double = -122, distance: Double, heading: Double,
        maximumZ: Int64 = 21, tileSize: Int64 = 256, file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let host = tileViewportHost(
            width: width, height: height, distance: distance, heading: heading, latitude: latitude, longitude: longitude)
        try host.addTileOverlay(overlay: tiles(
            try TileFolder(test: self).solidTemplate(TileFolder.northWest), maximumZ: maximumZ, tileSize: tileSize))

        let missing = pointsWithoutTiles(try snapshot(host), host, width: width, height: height)

        XCTAssertEqual(
            missing.count, 0,
            "\(width)x\(height) lat \(latitude) \(distance) m heading \(heading) maximumZ \(maximumZ) tileSize \(tileSize): "
                + "\(missing.prefix(4))",
            file: file, line: line)
    }

    func testTheGroundFollowsTheEdgesOfTheViewPastTheEdgeOfTheMercatorWorld() throws {
        let world = MKMapSize.world.width
        let host = MapKitViewHost(registrar: HandlerRetainingMessenger(), id: 0)
        host.mapView.frame = CGRect(x: 0, y: 0, width: 820, height: 1180)
        for latitude in [-70.0, -60, 0, 37.33, 60, 70, 84.5] {
            for distance in [200.0, 300, 500] {
                for heading in stride(from: 0.0, to: 360, by: 15) {
                    host.mapView.setCamera(MKMapCamera(
                        lookingAtCenter: CLLocationCoordinate2D(latitude: latitude, longitude: -122), fromDistance: distance,
                        pitch: 89, heading: heading), animated: false)
                    let ground = host.tileViewport().ground
                    for (near, far, x) in [(ground[0], ground[1], 0.0), (ground[3], ground[2], 820.0)] as [(MKMapPoint, MKMapPoint, CGFloat)] {
                        let midway = MapKitViewHost.straightMapPoint(
                            host.mapView.convert(CGPoint(x: x, y: 590), toCoordinateFrom: host.mapView))
                        let (toMidwayX, toMidwayY) = (
                            midway.x + ((near.x - midway.x) / world).rounded() * world - near.x, midway.y - near.y
                        )
                        let (toFarX, toFarY) = (far.x - near.x, far.y - near.y)
                        let sine = abs(toMidwayX * toFarY - toMidwayY * toFarX)
                            / (hypot(toMidwayX, toMidwayY) * hypot(toFarX, toFarY))
                        XCTAssertLessThan(
                            sine, 0.01,
                            "lat \(latitude) \(distance) m heading \(heading) edge x \(x): near \(near) far \(far) midway \(midway)")
                    }
                }
            }
        }
    }

    /// A painter over one 1,000-point-square tile well inside the ground, with an
    /// injected projection that counts its calls.
    private func painter(
        deepestSplit: Int = 40, project: @escaping (Int, MKMapPoint) -> CGPoint
    ) throws -> (paint: () throws -> Void, calls: () -> Int) {
        let middle = MKMapSize.world.width / 2
        let tile = MKMapRect(x: middle, y: middle, width: 1000, height: 1000)
        let around = tile.insetBy(dx: -1000, dy: -1000)
        let viewport = MapKitViewHost.TileViewport(
            coverage: around, center: MKMapPoint(x: tile.midX, y: tile.midY).coordinate,
            ground: [
                MKMapPoint(x: around.minX, y: around.minY), MKMapPoint(x: around.maxX, y: around.minY),
                MKMapPoint(x: around.maxX, y: around.maxY), MKMapPoint(x: around.minX, y: around.maxY),
            ])
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try XCTUnwrap(context.makeImage())
        var calls = 0
        var painter = TilePainter(
            viewport: viewport, context: context, deepestSplit: deepestSplit,
            patchBudget: TilePainter.patchBudget(forViewOf: CGSize(width: 390, height: 844))
        ) { point in
            calls += 1
            precondition(calls < 10_000_000, "the painter is still splitting after ten million projections")
            return project(calls, point)
        }
        return ({ try painter.paint(SnapshotTiles.Tile(mapRect: tile, image: image), covering: around) }, { calls })
    }

    private func assertPainterGivesUp(
        _ projection: @escaping (Int, MKMapPoint) -> CGPoint, file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let painter = try painter(project: projection)

        XCTAssertThrowsError(try painter.paint(), file: file, line: line) { error in
            XCTAssertEqual((error as? MapKitHostError)?.code, "snapshot-failed", file: file, line: line)
        }
        XCTAssertLessThan(
            painter.calls(), TilePainter.patchBudget(forViewOf: CGSize(width: 390, height: 844)) * 4 + 4,
            "it gave up only after splitting on", file: file, line: line)
    }

    func testAProjectionThatNeverSettlesFailsInsteadOfSplittingForever() throws {
        try assertPainterGivesUp { _, _ in CGPoint(x: CGFloat.nan, y: .nan) }
        // Twisted along the tile's middle column, at a scale where patches straddling
        // the twist stay above a pixel for 38 splits: a line of them, breeding.
        let middle = MKMapSize.world.width / 2 + 500
        try assertPainterGivesUp { _, point in
            let across = (point.x - middle) * 17_000_000
            return CGPoint(x: across, y: (point.y - middle + 1_000) * 17_000_000 * (across < 0 ? -1 : 1))
        }
    }

    private func assertPainterDrawsNothingAndFinishes(
        _ projection: @escaping (Int, MKMapPoint) -> CGPoint, file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let painter = try painter(project: projection)

        XCTAssertNoThrow(try painter.paint(), file: file, line: line)
        XCTAssertLessThan(painter.calls(), 100, file: file, line: line)
    }

    func testPatchesThatFaceAwayOrHaveNoSizeHaveNothingToDraw() throws {
        try assertPainterDrawsNothingAndFinishes { _, _ in CGPoint(x: 10, y: 10) }
        // The first three calls set the handedness; everything after comes back mirrored.
        try assertPainterDrawsNothingAndFinishes { call, point in
            CGPoint(x: (call <= 3 ? 1 : -1) * point.x / 1_000, y: point.y / 1_000)
        }
    }

    /// Along the Mercator world's edge MapKit projects patches with no area.
    func testAViewOfTheWorldsEdgeDrawsItsTilesAndFinishes() throws {
        try assertSteepSnapshotHasNoHoles(
            width: 390, height: 844, latitude: 85.05, longitude: 0, distance: 200, heading: 0, maximumZ: 3)
    }

    func testThePatchBudgetIsWellAboveWhatALargeViewNeeds() {
        XCTAssertGreaterThan(TilePainter.patchBudget(forViewOf: CGSize(width: 2560, height: 1440)), 87_404 * 5)
    }

    func testATileThatWontSettleFailsTheSnapshot() throws {
        let host = tileViewportHost(width: 390, height: 844, distance: 200)
        try host.addTileOverlay(overlay: tiles(try TileFolder(test: self).solidTemplate(TileFolder.northWest), id: "coarse"))
        let original = MapKitViewHost.deepestPatchSplit
        MapKitViewHost.deepestPatchSplit = 1
        defer { MapKitViewHost.deepestPatchSplit = original }

        assertSnapshotFails(host, mentioning: "didn't settle")
    }

    func testTilesFillAViewAtThePitchCap() throws {
        try assertSteepSnapshotHasNoHoles(width: 390, height: 844, latitude: 37.33, distance: 200, heading: 30)
        try assertSteepSnapshotHasNoHoles(width: 820, height: 1180, latitude: 37.33, distance: 300, heading: 30)
        try assertSteepSnapshotHasNoHoles(width: 820, height: 1180, latitude: 37.33, distance: 500, heading: 30)
    }

    func testTilesFillAViewWhoseFarGroundPassesTheEdgeOfTheMercatorWorld() throws {
        try assertSteepSnapshotHasNoHoles(width: 820, height: 1180, latitude: 70, distance: 200, heading: 30)
        try assertSteepSnapshotHasNoHoles(width: 820, height: 1180, latitude: 60, distance: 300, heading: 330)
        try assertSteepSnapshotHasNoHoles(width: 390, height: 844, latitude: 60, distance: 200, heading: 330)
        try assertSteepSnapshotHasNoHoles(width: 820, height: 1180, latitude: -60, distance: 300, heading: 160)
        try assertSteepSnapshotHasNoHoles(width: 820, height: 1180, latitude: 84.5, distance: 300, heading: 0)
    }

    func testCoarseTilesFillASteepViewRightUpToTheCamera() throws {
        try assertSteepSnapshotHasNoHoles(width: 390, height: 844, latitude: 37.33, distance: 1000, heading: 30, maximumZ: 12)
        try assertSteepSnapshotHasNoHoles(width: 390, height: 844, latitude: 37.33, distance: 1000, heading: 30, maximumZ: 14)
        try assertSteepSnapshotHasNoHoles(width: 390, height: 844, latitude: 37.33, distance: 200, heading: 30, maximumZ: 16)
        try assertSteepSnapshotHasNoHoles(width: 820, height: 1180, latitude: 37.33, distance: 500, heading: 30, maximumZ: 14)
        try assertSteepSnapshotHasNoHoles(width: 390, height: 844, latitude: 37.33, distance: 200, heading: 30, tileSize: 1024)
    }

    func testBelowMinimumZASnapshotShowsTheBaseMapOnTheFarGround() throws {
        let host = tileViewportHost(width: 390, height: 844, distance: 200)
        try host.addTileOverlay(overlay: tiles(
            try TileFolder(test: self).solidTemplate(TileFolder.northWest), minimumZ: 18, maximumZ: 21))

        let shot = try snapshot(host)

        let pixelsPerPoint = CGFloat(shot.width) / 390
        func pixel(_ y: CGFloat) -> (r: Int, g: Int, b: Int, a: Int) {
            shot.rgba(atPixel: CGPoint(x: 195 * pixelsPerPoint, y: y * pixelsPerPoint))
        }
        assertColor(pixel(830), TileFolder.northWest, "the near ground")
        assertSkyIsUncovered(pixel(60), "the far ground, which would need tiles below minimumZ")
    }

    private func assertSkyIsUncovered(_ pixel: (r: Int, g: Int, b: Int, a: Int), _ what: String) {
        XCTAssertFalse(pixel.r > 230 && pixel.g < 30 && pixel.b > 230, "\(what) is covered by a tile: \(pixel)")
    }

    /// The empty view stands in for Apple's server: it answers, with an error
    /// of its own, only after `dispose`.
    func testDisposeDuringASnapshotFailsItOnce() async throws {
        let host = MapKitViewHost(registrar: HandlerRetainingMessenger(), id: 0)
        var errors: [MapKitHostError?] = []
        host.takeSnapshot(options: PlatformSnapshotOptions(
            showsPointsOfInterest: false, showsAnnotations: true, showsOverlays: true)) {
            if case .failure(let error) = $0 { errors.append(error as? MapKitHostError) } else { errors.append(nil) }
        }

        try host.dispose()
        // Main-actor tasks run in order: the snapshot's own answer is in by then.
        await Task { @MainActor in }.value

        XCTAssertEqual(errors.map { $0?.code }, ["snapshot-failed"])
        XCTAssertTrue(errors.first??.message?.contains("disposed") == true, "\(errors)")
    }

    func testABatchLetsGoOfItsBytesOnceItsOutcomeIsKnown() async throws {
        let folder = try TileFolder(test: self)
        let overlay = FlutterTileOverlay(fromPlatform: tiles(folder.template))
        let request = TileRequest(
            overlay: overlay, path: MKTileOverlayPath(x: 1, y: 1, z: 2, contentScaleFactor: 1),
            mapRect: MKMapRect(x: 0, y: 0, width: 1, height: 1))
        weak var released: TileBatch?

        let loaded: [Data] = try await withCheckedThrowingContinuation { continuation in
            let batch = TileBatch(requests: [request], continuation: continuation)
            released = batch
            batch.start(deadline: 3600)
        }

        XCTAssertEqual(loaded.count, 1)
        for _ in 0..<40 where released != nil {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertNil(released, "the deadline timer keeps the batch and its bytes alive")
    }

    func testAFailedBatchLetsGoOfTheBytesItAlreadyHas() async throws {
        let server = try StalledTileServer()
        defer { server.stop() }
        let folder = try TileFolder(test: self)
        func request(_ template: String) -> TileRequest {
            TileRequest(
                overlay: FlutterTileOverlay(fromPlatform: tiles(template)),
                path: MKTileOverlayPath(x: 1, y: 1, z: 2, contentScaleFactor: 1),
                mapRect: MKMapRect(x: 0, y: 0, width: 1, height: 1))
        }
        var batch: TileBatch?

        do {
            _ = try await withCheckedThrowingContinuation { continuation in
                let started = TileBatch(requests: [request(folder.template), request(server.template)], continuation: continuation)
                batch = started
                started.start(deadline: 1)
            } as [Data]
            XCTFail("a stalled tile must fail the batch")
        } catch {
            XCTAssertTrue("\(error)".isEmpty == false)
        }

        XCTAssertEqual(batch?.heldBytes, 0)
    }

    func testATileArrivingAfterTheOutcomeIsIgnored() throws {
        let server = try PngTileServer(png: try TileFolder(test: self).png(TileFolder.northWest))
        defer { server.stop() }
        server.hold()
        let host = oceanHost()
        try host.addTileOverlay(overlay: tiles(server.template, id: "late"))
        try host.addTileOverlay(overlay: tiles("file:///no/such/tiles/{z}/{x}/{y}.png", id: "missing"))

        assertSnapshotFails(host, mentioning: "missing")
        server.release()

        RunLoop.main.run(until: Date().addingTimeInterval(1))
    }

    func testCircleKeepsItsRadiusUnderARotatedCamera() throws {
        for heading in [0.0, 45, 90] {
            let host = oceanHost(heading: heading)
            try host.updateCircles(toAdd: [greenCircle(radius: 20_000)], toChange: [], idsToRemove: [])
            let radiusInDegrees = 20_000.0 / 111_320

            let shot = try snapshot(host)

            for (lat, lon) in [(0.8, 0.0), (-0.8, 0.0), (0.0, 0.8), (0.0, -0.8)] {
                assertColor(
                    shot.rgba(at: point(host, lat * radiusInDegrees, lon * radiusInDegrees)), (0, 255, 0),
                    "inside the circle at heading \(heading) (\(lat), \(lon))")
                let outside = shot.rgba(at: point(host, lat * 1.5 * radiusInDegrees, lon * 1.5 * radiusInDegrees))
                XCTAssertFalse(
                    outside.g > 200 && outside.r < 60 && outside.b < 60,
                    "outside the circle at heading \(heading) (\(lat), \(lon)) is \(outside)")
            }
        }
    }
}
