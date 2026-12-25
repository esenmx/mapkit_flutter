import Foundation
import MapKit

#if os(iOS)
import Flutter
#elseif os(macOS)
import FlutterMacOS
#endif

@MainActor
class TouchHandler {

    /// A tap on an annotation view selects the annotation; it is not a map tap.
    static func handleMapTaps(tap: PlatformGestureRecognizer, flutterApi: FlutterEventSender?, in view: MKMapView) {
        let locationInView = tap.location(in: view)
        guard annotationView(at: locationInView, in: view) == nil else { return }
        let coord: CLLocationCoordinate2D = view.convert(locationInView, toCoordinateFrom: view)
        handleMapTap(at: coord, flutterApi: flutterApi, in: view)
    }

    /// The top-most annotation view at `point` that takes touches.
    static func annotationView(at point: CGPoint, in view: MKMapView) -> MKAnnotationView? {
        // MapKit draws by the layer's position: the priority first, then how far
        // south the pin is. The priority alone decides until MapKit has set it.
        func height(_ pin: MKAnnotationView) -> (CGFloat, Float) {
            (pin.platformZPosition, (pin.isSelected ? pin.selectedZPriority : pin.zPriority).rawValue)
        }
        return annotationViews(in: view)
            .filter { pin in
                ((pin.annotation as? FlutterAnnotation)?.isEnabled ?? true) && covers(pin, point, in: view)
            }
            // At the same height, later subviews draw above earlier ones.
            .reduce(nil) { top, pin in
                guard let top, height(top) > height(pin) else { return pin }
                return top
            }
    }

    /// Whether `point` of `view` lies on `pin`. A selected marker's balloon grows
    /// far beyond the view's bounds.
    static func covers(_ pin: MKAnnotationView, _ point: CGPoint, in view: MKMapView) -> Bool {
        let areas = pin is MKMarkerAnnotationView && pin.isSelected ? pin.subviews.map(\.frame) : []
        return ([pin.bounds] + areas).contains { pin.convert($0, to: view).contains(point) }
    }

    /// Every visible annotation view, bottom to top. Walks the subviews rather
    /// than hit-testing: macOS `MKMapView.hitTest` answers with the map itself.
    static func annotationViews(in parent: PlatformView) -> [MKAnnotationView] {
        parent.subviews.flatMap { child -> [MKAnnotationView] in
            guard !child.isHidden, child.platformAlpha > 0 else { return [] }
            if let pin = child as? MKAnnotationView { return [pin] }
            return annotationViews(in: child)
        }
    }

    /// Fires only the top-most visible consuming overlay under the tap
    /// (`.aboveLabels`, then `.aboveRoads`, each top-first); otherwise the map tap.
    static func handleMapTap(at coord: CLLocationCoordinate2D, flutterApi: FlutterEventSender?, in view: MKMapView) {
        // Both levels list bottom-to-top, so the reversed concatenation is labels then roads, each top-first.
        for overlay in (view.overlays(in: .aboveRoads) + view.overlays(in: .aboveLabels)).reversed() {
            if let polyline = overlay as? any StyledPolyline {
                // At least the visible stroke: half the line width either side,
                // never less than an 8-point finger slop.
                let tolerance = max(8, polyline.lineWidth / 2)
                guard !polyline.isHidden, polyline.isConsumingTapEvents,
                      polyline.contains(coordinate: coord, mapView: view, tolerance: tolerance) else { continue }
                let id = polyline.id
                flutterApi?.send { try $0.onPolylineTap(polylineId: id) }
                return
            } else if let polygon = overlay as? FlutterPolygon {
                guard !polygon.isHidden, polygon.isConsumingTapEvents, polygon.contains(coordinate: coord) else { continue }
                let id = polygon.id
                flutterApi?.send { try $0.onPolygonTap(polygonId: id) }
                return
            } else if let circle = overlay as? FlutterCircle {
                guard !circle.isHidden, circle.isConsumingTapEvents, circle.contains(coordinate: coord) else { continue }
                let id = circle.id
                flutterApi?.send { try $0.onCircleTap(circleId: id) }
                return
            }
        }
        let coordinate = PlatformCoordinate.from(coord)
        flutterApi?.send { try $0.onMapTap(coordinate: coordinate) }
    }
}
