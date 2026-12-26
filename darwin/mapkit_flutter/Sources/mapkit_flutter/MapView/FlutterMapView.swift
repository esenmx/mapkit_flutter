import Foundation
import MapKit

#if os(iOS)
import Flutter
import UIKit
#elseif os(macOS)
import AppKit
import FlutterMacOS
#endif

class FlutterMapView: MKMapView, PlatformGestureRecognizerDelegate {
    weak var flutterApi: FlutterEventSender?

    /// Camera moves made while the view has no size, oldest first; replayed
    /// once it has real bounds so MapKit doesn't resolve them against a zero
    /// rect, and so a move made in `onMapCreated` outlives the initial camera.
    /// A padded move waits until the view has room for it, and later moves wait
    /// behind it.
    /// At most one move of each kind, in camera, region, center order: a camera
    /// move sets every camera property, a region move the center and zoom, a
    /// center move only the center, so each drops the queued moves it overwrites.
    private(set) var pendingMoves: [CameraMove] = []

    /// The last configuration Dart pushed.
    private(set) var appliedConfiguration: PlatformMapConfiguration?

    #if os(iOS)
    /// UIKit's initial `layoutMargins`, captured before any Dart override so
    /// clearing `layoutMargins` back to `nil` restores it.
    private var defaultLayoutMargins: UIEdgeInsets = .zero
    #endif

    override init(frame frameRect: CGRect) {
        super.init(frame: frameRect)
        #if os(iOS)
        defaultLayoutMargins = self.layoutMargins
        #endif
        registerDefaultAnnotationViews()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        #if os(iOS)
        defaultLayoutMargins = self.layoutMargins
        #endif
        registerDefaultAnnotationViews()
    }

    convenience init() {
        self.init(frame: CGRect.zero)
        initialiseTapGestureRecognizers()
    }

    private func registerDefaultAnnotationViews() {
        self.register(PinMarkerView.self, forAnnotationViewWithReuseIdentifier: "FlutterMarkerAnnotationView")
        self.register(PinImageView.self, forAnnotationViewWithReuseIdentifier: "FlutterCustomAnnotationView")
        self.register(MKMarkerAnnotationView.self, forAnnotationViewWithReuseIdentifier: "mapkit.cluster")
    }

    #if os(iOS)
    override func layoutSubviews() {
        super.layoutSubviews()
        reapplyPendingCamera()
    }
    #elseif os(macOS)
    override func layout() {
        super.layout()
        reapplyPendingCamera()
    }
    #endif

    private func reapplyPendingCamera() {
        guard hasLayout else { return }
        // Taken out first: MapKit may lay out inside `apply` and call this again.
        let ready = Array(pendingMoves.prefix { hasRoom(for: $0) })
        pendingMoves.removeFirst(ready.count)
        for move in ready {
            apply(move, animated: false)
        }
    }

    // MARK: - Camera

    enum CameraMove {
        case camera(MKMapCamera)
        case region(MKCoordinateRegion)
        /// Replaces `region` when the call has an edge padding.
        case paddedRect(MKMapRect, PlatformInsets)
        case center(CLLocationCoordinate2D)
    }

    /// Applies `move` now and, while the view has no size, queues it for
    /// replay. Once sized, queued moves replay first, even before the next
    /// layout pass, so they never land on top of a later move. A padded move
    /// that has to wait isn't applied before its replay; on a sized view that
    /// has no room for it, it throws.
    func move(_ move: CameraMove, animated: Bool) throws {
        reapplyPendingCamera()
        guard hasRoom(for: move) else {
            guard !hasLayout else {
                throw mapKitError(.invalidArgument, "edgePadding leaves no room in a map of \(bounds.size) points.")
            }
            enqueue(move)
            return
        }
        if !hasLayout || !pendingMoves.isEmpty {
            enqueue(move)
            // It replaced every waiting move and is applied right below.
            if hasLayout, pendingMoves.count == 1 { pendingMoves = [] }
        }
        apply(move, animated: animated && hasLayout)
    }

    /// Whether a padded move leaves some of the map free; other moves always fit.
    private func hasRoom(for move: CameraMove) -> Bool {
        guard case .paddedRect(_, let padding) = move else { return true }
        var free = bounds.size
        #if os(iOS)
        free.width -= layoutMargins.left + layoutMargins.right
        free.height -= layoutMargins.top + layoutMargins.bottom
        #endif
        return free.width > padding.left + padding.right && free.height > padding.top + padding.bottom
    }

    private func enqueue(_ move: CameraMove) {
        switch move {
        case .camera:
            pendingMoves = []
        case .region, .paddedRect:
            pendingMoves.removeAll { if case .camera = $0 { false } else { true } }
        case .center:
            pendingMoves.removeAll { if case .center = $0 { true } else { false } }
        }
        pendingMoves.append(move)
    }

    private func apply(_ move: CameraMove, animated: Bool) {
        switch move {
        case .camera(let camera): setCamera(camera, animated: animated)
        case .region(let region): setRegion(region, animated: animated)
        case .paddedRect(let rect, let padding): setVisibleMapRect(rect, edgePadding: padding, animated: animated)
        case .center(let center): setCenter(center, animated: animated)
        }
    }

    /// The live camera; callers check `hasLayout` first — a zero-sized view
    /// reports a degenerate camera (distance 0).
    func currentPlatformCamera() -> PlatformMapCamera {
        return .from(self.camera)
    }

    /// Whether the view has real bounds; camera and region reads, conversions
    /// and snapshots are meaningless before the first layout.
    var hasLayout: Bool { bounds.size != .zero }

    func currentPlatformRegion() -> PlatformCoordinateRegion? {
        guard hasLayout else { return nil }
        return .from(self.region)
    }

    // MARK: - Configuration

    /// Applies a Dart configuration. Everything MapKit could reject is
    /// resolved first, so a throw leaves the map unchanged.
    func apply(configuration config: PlatformMapConfiguration) throws {
        let mapConfiguration = try Self.makeMapConfiguration(config)
        let trackingMode = try config.userTrackingMode.mkMode()
        let zoomRange = try Self.zoomRange(config.cameraZoomRange)
        let boundary = try config.cameraBoundary.map { region in
            guard let boundary = MKMapView.CameraBoundary(coordinateRegion: region.mkRegion) else {
                throw mapKitError(.invalidArgument, "MapKit rejects cameraBoundary \(region.mkRegion).")
            }
            return boundary
        }

        let previousTrackingMode = appliedConfiguration?.userTrackingMode
        #if os(iOS)
        let previousLayoutMargins = appliedConfiguration?.layoutMargins
        #endif
        appliedConfiguration = config
        self.preferredConfiguration = mapConfiguration

        self.showsCompass = config.showsCompass
        self.showsScale = config.showsScale

        self.isRotateEnabled = config.isRotateEnabled
        self.isScrollEnabled = config.isScrollEnabled
        self.isPitchEnabled = config.isPitchEnabled
        self.isZoomEnabled = config.isZoomEnabled

        // Like MKMapView, never prompts for location permission: the app owns
        // authorization, and a denied or undetermined status surfaces through
        // `mapView(_:didFailToLocateUserWithError:)`.
        self.showsUserLocation = config.showsUserLocation
        self.showsUserTrackingButton = config.showsUserTrackingButton

        // MapKit drops to `.none` when the user pans and reports it through
        // `mapView(_:didChange:animated:)`; unrelated config changes must not
        // snap back.
        if config.userTrackingMode != previousTrackingMode {
            self.setUserTrackingMode(trackingMode, animated: false)
        }

        // Always assign — nil clears a previously-set range/boundary.
        self.cameraZoomRange = zoomRange
        self.cameraBoundary = boundary

        #if os(iOS)
        self.insetsLayoutMarginsFromSafeArea = config.insetsLayoutMarginsFromSafeArea
        if let margins = config.layoutMargins {
            self.layoutMargins = UIEdgeInsets(
                top: margins.top,
                left: margins.left,
                bottom: margins.bottom,
                right: margins.right
            )
        } else if previousLayoutMargins != nil {
            self.layoutMargins = defaultLayoutMargins
        }
        // `selectableMapFeatures` / `MKMapFeatureOptions` are iOS-only.
        self.selectableMapFeatures = Self.mapFeatureOptions(config.selectableMapFeatures)
        #endif
    }

    private static func zoomRange(_ range: PlatformCameraZoomRange?) throws -> MKMapView.CameraZoomRange? {
        guard let range, range.minCenterCoordinateDistance != nil || range.maxCenterCoordinateDistance != nil else {
            return nil
        }
        guard let zoomRange = MKMapView.CameraZoomRange(
            minCenterCoordinateDistance: range.minCenterCoordinateDistance ?? MKMapCameraZoomDefault,
            maxCenterCoordinateDistance: range.maxCenterCoordinateDistance ?? MKMapCameraZoomDefault
        ) else {
            throw mapKitError(
                .invalidArgument,
                "MapKit rejects cameraZoomRange min \(String(describing: range.minCenterCoordinateDistance)) "
                    + "max \(String(describing: range.maxCenterCoordinateDistance)).")
        }
        return zoomRange
    }

    /// The `MKMapConfiguration` for a Dart configuration; shared by the live map and snapshots.
    nonisolated static func makeMapConfiguration(
        _ config: PlatformMapConfiguration,
        hidingPointsOfInterest: Bool = false
    ) throws -> MKMapConfiguration {
        let elevationStyle: MKMapConfiguration.ElevationStyle =
            config.elevationStyle == .realistic ? .realistic : .flat
        let filter = hidingPointsOfInterest ? .excludingAll : try poiFilter(from: config.pointOfInterestFilter)

        switch config.kind {
        case .imagery:
            let configuration = MKImageryMapConfiguration()
            configuration.elevationStyle = elevationStyle
            return configuration
        case .hybrid:
            let configuration = MKHybridMapConfiguration()
            configuration.elevationStyle = elevationStyle
            if let filter {
                configuration.pointOfInterestFilter = filter
            }
            configuration.showsTraffic = config.showsTraffic
            return configuration
        case .standard:
            let configuration = MKStandardMapConfiguration()
            configuration.elevationStyle = elevationStyle
            if config.emphasisStyle == .muted {
                configuration.emphasisStyle = .muted
            }
            if let filter {
                configuration.pointOfInterestFilter = filter
            }
            configuration.showsTraffic = config.showsTraffic
            return configuration
        }
    }

    /// `category` maps a wire category to MapKit's (nil when the running OS
    /// predates it); injectable so the unavailable path is testable on any OS.
    nonisolated static func poiFilter(
        from filter: PlatformPointOfInterestFilter?,
        category: (PlatformPointOfInterestCategory) -> MKPointOfInterestCategory? = \.mkCategory
    ) throws -> MKPointOfInterestFilter? {
        guard let filter = filter else { return nil }
        func categories() throws -> [MKPointOfInterestCategory] {
            try filter.categories.map { wire in
                guard let mk = category(wire) else {
                    throw mapKitError(
                        .unavailablePoiCategory,
                        "MKPointOfInterestCategory.\(wire) needs \(wire.introducedIn).")
                }
                return mk
            }
        }
        switch filter.mode {
        case .none:
            return MKPointOfInterestFilter.excludingAll
        case .all:
            return MKPointOfInterestFilter.includingAll
        case .including:
            return MKPointOfInterestFilter(including: try categories())
        case .excluding:
            return MKPointOfInterestFilter(excluding: try categories())
        }
    }

    #if os(iOS)
    private static func mapFeatureOptions(_ features: [PlatformMapFeatureOptions]) -> MKMapFeatureOptions {
        var options: MKMapFeatureOptions = []
        for feature in features {
            switch feature {
            case .pointsOfInterest: options.insert(.pointsOfInterest)
            case .territories: options.insert(.territories)
            case .physicalFeatures: options.insert(.physicalFeatures)
            }
        }
        return options
    }
    #endif

    /// Detaches every delegate and drops map content so the view holds nothing after `dispose`.
    func tearDown() {
        delegate = nil
        flutterApi = nil
        showsUserLocation = false
        removeAnnotations(annotations)
        removeOverlays(overlays)
    }

    /// Flutter annotations sorted bottom-to-top, matching their on-map
    /// stacking, for snapshot drawing.
    func getMapViewAnnotations() -> [FlutterAnnotation] {
        let flutter = self.annotations.compactMap { $0 as? FlutterAnnotation }
        return flutter.sorted(by: { $0.zPriority < $1.zPriority })
    }

    // MARK: - Gestures

    private func initialiseTapGestureRecognizers() {
        #if os(iOS)
        // Camera moves arrive via the delegate (`mapViewDidChangeVisibleRegion`).
        let doubleTapGesture = UITapGestureRecognizer(target: self, action: nil)
        doubleTapGesture.numberOfTapsRequired = 2
        let longTapGesture = UILongPressGestureRecognizer(target: self, action: #selector(longTap))
        longTapGesture.delegate = ownGestures
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(onTap))
        tapGesture.require(toFail: doubleTapGesture)
        self.addGestureRecognizer(longTapGesture)
        self.addGestureRecognizer(doubleTapGesture)
        self.addGestureRecognizer(tapGesture)
        #elseif os(macOS)
        // macOS MKMapView pans/zooms/rotates natively; only tap and long-press
        // need bridging to Flutter. Camera moves arrive via the delegate.
        // Like iOS taps, a click waits out a double-click, which zooms instead.
        let doubleClickGesture = NSClickGestureRecognizer(target: nil, action: nil)
        doubleClickGesture.numberOfClicksRequired = 2
        doubleClickGesture.delegate = ownGestures
        let clickGesture = NSClickGestureRecognizer(target: self, action: #selector(onTap))
        clickGesture.delegate = ownGestures
        self.addGestureRecognizer(doubleClickGesture)
        self.addGestureRecognizer(clickGesture)
        let pressGesture = NSPressGestureRecognizer(target: self, action: #selector(longTap))
        pressGesture.delegate = ownGestures
        self.addGestureRecognizer(pressGesture)
        #endif
    }

    @objc func longTap(_ sender: PlatformGestureRecognizer) {
        guard sender.state == .began else { return }
        let locationInView = sender.location(in: self)
        let locationOnMap = self.convert(locationInView, toCoordinateFrom: self)
        let coordinate = PlatformCoordinate.from(locationOnMap)
        self.flutterApi?.send { try $0.onMapLongPress(coordinate: coordinate) }
    }

    @objc func onTap(_ tap: PlatformGestureRecognizer) {
        #if os(iOS)
        guard tap.state == .recognized else { return }
        #endif
        TouchHandler.handleMapTaps(tap: tap, flutterApi: self.flutterApi, in: self)
    }

    #if os(iOS)
    /// MapKit's press, if it last began on a pin that it drags. Still set after the
    /// drag, until the press begins elsewhere.
    private weak var dragPress: UIGestureRecognizer?

    /// MapKit drags a pin with a press, but only one that was selected before; the
    /// same press selects the others.
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard super.gestureRecognizerShouldBegin(gestureRecognizer) else { return false }
        if gestureRecognizer is UILongPressGestureRecognizer {
            if dragsPin(at: gestureRecognizer.location(in: self)) {
                dragPress = gestureRecognizer
            } else if dragPress === gestureRecognizer {
                dragPress = nil
            }
        }
        return true
    }

    private func dragsPin(at point: CGPoint) -> Bool {
        func distance(_ pin: MKAnnotationView) -> CGFloat {
            let area = pin.convert(pin.bounds, to: self)
            return hypot(max(area.minX - point.x, 0, point.x - area.maxX), max(area.minY - point.y, 0, point.y - area.maxY))
        }
        // MapKit takes the pin nearest to the finger, up to 10 points beside it. A
        // selected marker's balloon doesn't count.
        let near = TouchHandler.annotationViews(in: self).filter { $0.isEnabled && distance($0) <= 10 }
        guard let nearest = near.map(distance).min() else { return false }
        return near.contains { $0.isDraggable && $0.isSelected && distance($0) == nearest }
    }

    /// Asked about MapKit's own recognizers, whose delegate is the map. The map
    /// must not pan along with a dragged pin; any other press leaves it free to move.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        let pair = [gestureRecognizer, otherGestureRecognizer]
        guard let dragPress, pair.contains(where: { $0 === dragPress }) else { return true }
        return pair.allSatisfy { $0 is UILongPressGestureRecognizer }
    }

    private let ownGestures = OwnGestures()

    /// Lets the map pan, zoom and turn after a long press; it would block them
    /// until every finger has lifted. A tap still can't follow a long press.
    private final class OwnGestures: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            !(otherGestureRecognizer is UITapGestureRecognizer)
        }
    }
    #elseif os(macOS)
    private let ownGestures = OwnGestures()

    /// The delegate of the recognizers added above, never the map itself:
    /// `MKMapView` is the delegate of MapKit's own and has these methods privately.
    /// Overriding them there let one click select a pin and deselect it again.
    private final class OwnGestures: NSObject, NSGestureRecognizerDelegate {
        /// Leaves a press on a draggable pin to MapKit: it drags with a press
        /// recognizer too, and the map's long press would win.
        func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer, shouldAttemptToRecognizeWith event: NSEvent) -> Bool {
            guard gestureRecognizer is NSPressGestureRecognizer, let map = gestureRecognizer.view as? MKMapView else {
                return true
            }
            let point = map.convert(event.locationInWindow, from: nil)
            return TouchHandler.annotationView(at: point, in: map)?.isDraggable != true
        }

        func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: NSGestureRecognizer) -> Bool {
            return true
        }

        func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer,
                               shouldRequireFailureOf otherGestureRecognizer: NSGestureRecognizer) -> Bool {
            (gestureRecognizer as? NSClickGestureRecognizer)?.numberOfClicksRequired == 1
                && (otherGestureRecognizer as? NSClickGestureRecognizer)?.numberOfClicksRequired == 2
        }
    }
    #endif
}

extension PlatformUserTrackingMode {
    func mkMode() throws -> MKUserTrackingMode {
        switch self {
        case .none: return .none
        case .follow: return .follow
        case .followWithHeading:
            #if os(iOS)
            return .followWithHeading
            #elseif os(macOS)
            throw mapKitError(.unsupportedPlatform, "userTrackingMode followWithHeading is iOS only.")
            #endif
        }
    }

    init(mkMode: MKUserTrackingMode) {
        switch mkMode {
        case .none: self = .none
        case .follow: self = .follow
        #if os(iOS)
        case .followWithHeading: self = .followWithHeading
        #endif
        @unknown default: self = .none
        }
    }
}
