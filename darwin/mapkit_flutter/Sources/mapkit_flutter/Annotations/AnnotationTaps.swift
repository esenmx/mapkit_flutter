import Foundation
import MapKit

#if os(iOS)
import Flutter
import UIKit
import UIKit.UIGestureRecognizerSubclass
#elseif os(macOS)
import AppKit
import FlutterMacOS
#endif

/// Taps on annotations and clusters that consume them. A recognizer reports
/// one as the finger lifts; a selection MapKit makes anyway, half a second
/// later (a touch a few points beside the pin, a screen reader's activation),
/// is turned into a tap and undone.
extension MapKitViewHost {
    func consumesTap(_ annotation: MKAnnotation?) -> Bool {
        if let pin = annotation as? FlutterAnnotation { return pin.consumeTapEvents }
        if annotation is MKClusterAnnotation {
            return self.mapView.appliedConfiguration?.clusterConsumesTapEvents ?? false
        }
        return false
    }

    func deliverTap(on annotation: MKAnnotation?) {
        if let pin = annotation as? FlutterAnnotation {
            let id = pin.id
            self.flutterApi.send { try $0.onAnnotationTap(annotationId: id) }
        } else if let cluster = annotation as? MKClusterAnnotation {
            let ids = cluster.memberAnnotations.compactMap { ($0 as? FlutterAnnotation)?.id }
            self.flutterApi.send { try $0.onClusterTap(annotationIds: ids) }
        }
    }

    /// MapKit calls `didDeselect` at once or later, hence a mark and not a flag.
    func revertSelection(of annotation: MKAnnotation) {
        if let pin = annotation as? FlutterAnnotation { self.revertedSelections.insert(pin.id) }
        self.mapView.deselectAnnotation(annotation, animated: false)
    }

    #if os(iOS)
    @objc func onAnnotationTapped(_ tap: AnnotationTapGestureRecognizer) {
        guard let pin = tap.pin, tap.isTap, !self.isPressed(pin) else { return }
        self.deliverTap(on: tap.annotation)
    }

    /// Whether the touch on `view` is a press and not a tap: the map reported it
    /// as a long press, or the finger is still down. MapKit selects 0.2 seconds
    /// into a press, and again whenever the finger moves.
    func isPressed(_ view: MKAnnotationView) -> Bool {
        let map = self.mapView
        return sequence(first: view as UIView, next: { $0 === map ? nil : $0.superview }).contains { parent in
            (parent.gestureRecognizers ?? []).contains { recognizer in
                guard recognizer is UILongPressGestureRecognizer else { return false }
                switch recognizer.state {
                case .began, .changed: return true
                case .ended: return parent === map
                default: return false
                }
            }
        }
    }
    #elseif os(macOS)
    @objc func onAnnotationClicked(_ click: AnnotationClickGestureRecognizer) {
        self.deliverTap(on: click.annotation)
    }

    /// Whether the button is still down in a press. MapKit's own press selects
    /// once the click it waits for gives up, after half a second.
    func isPressed(_ view: MKAnnotationView) -> Bool {
        self.mapView.gestureRecognizers.contains {
            $0 is NSPressGestureRecognizer && ($0.state == .began || $0.state == .changed)
        }
    }
    #endif
}

#if os(iOS)
/// Reports a tap as the finger lifts; MapKit's selection first waits out a double tap.
///
/// Sits on the map view: a selected marker's balloon is drawn outside its view's
/// bounds, and where pins overlap UIKit gives the touch to the view added last,
/// whichever MapKit draws on top.
///
/// Not a `UITapGestureRecognizer`: that one fails 1.5 seconds into a touch, and
/// MapKit's press, which waits for it, then selects the pin and closes another.
final class AnnotationTapGestureRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    weak var host: MapKitViewHost?

    /// The top-most pin under the finger, and its annotation at that moment.
    private(set) weak var pin: MKAnnotationView?
    private(set) var annotation: MKAnnotation?

    /// Whether one finger alone lifted on the pin, or close to where it landed, and
    /// the map didn't take the touch for a pan or a pinch.
    private(set) var isTap = false
    private var landing = CGPoint.zero
    private var isTaken = false

    init(host: MapKitViewHost) {
        self.host = host
        super.init(target: host, action: #selector(MapKitViewHost.onAnnotationTapped))
        self.delegate = self
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let host else { return false }
        let map = host.mapView
        let point = touch.location(in: map)
        guard let pin = TouchHandler.annotationView(at: point, in: map), host.consumesTap(pin.annotation) else {
            return false
        }
        // Not for a touch on something that covers the pin: a callout, which is
        // a subview outside its own pin's bounds, or a control of the map.
        let touched = sequence(first: touch.view, next: { $0?.superview }).lazy
            .compactMap { $0 as? MKAnnotationView }.first
        guard touched.map({ $0.bounds.contains(touch.location(in: $0)) })
                ?? touch.view.map({ pin.isDescendant(of: $0) }) ?? false else { return false }
        self.pin = pin
        self.annotation = pin.annotation
        self.landing = point
        self.isTap = false
        self.isTaken = false
        return true
    }

    /// Two fingers on pins are no tap. Doesn't fail, or MapKit's press takes over
    /// and selects the pin under the first one.
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if (event.touches(for: self) ?? touches).count > 1 { self.isTaken = true }
    }

    /// Recognizes once the last finger lifts, wherever that is: MapKit's selections
    /// must fail.
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard !hasFingersDown(event) else { return }
        if let point = touches.first?.location(in: view), let map = host?.mapView, let pin {
            let slip = hypot(point.x - landing.x, point.y - landing.y)
            self.isTap = !isTaken && (slip <= 10 || TouchHandler.covers(pin, point, in: map))
        }
        self.state = .recognized
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        self.isTaken = true
        if !hasFingersDown(event) { self.state = .failed }
    }

    private func hasFingersDown(_ event: UIEvent) -> Bool {
        (event.touches(for: self) ?? []).contains { $0.phase != .ended && $0.phase != .cancelled }
    }

    /// Makes MapKit's selection fail once this recognizes: the one on a tap, and
    /// the one 0.2 seconds into a press, with the finger still down. The map's
    /// own long press doesn't wait.
    func gestureRecognizer(
        _ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
    ) -> Bool {
        other is UITapGestureRecognizer
            || (other is UILongPressGestureRecognizer && other.view !== host?.mapView)
    }

    /// UIKit asks this when `other` takes the touch. Never gives it up, or
    /// MapKit's press takes over and selects.
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool {
        if !(other is UILongPressGestureRecognizer) { self.isTaken = true }
        return false
    }
}
#elseif os(macOS)
/// Reports a click at once; MapKit's selection first waits out a double click.
///
/// Sits on the map view, where MapKit's own recognizers are, and is its own
/// delegate: `MKMapView` is the delegate of MapKit's, and a delegate method
/// added in `FlutterMapView` replaces MapKit's private one for all of them.
final class AnnotationClickGestureRecognizer: NSClickGestureRecognizer, NSGestureRecognizerDelegate {
    weak var host: MapKitViewHost?

    init(host: MapKitViewHost) {
        self.host = host
        super.init(target: host, action: #selector(MapKitViewHost.onAnnotationClicked))
        self.delegate = self
    }

    required init?(coder: NSCoder) { nil }

    /// The top-most annotation under the pointer.
    var annotation: MKAnnotation? {
        guard let map = host?.mapView else { return nil }
        return TouchHandler.annotationView(at: self.location(in: map), in: map)?.annotation
    }

    func gestureRecognizerShouldBegin(_ recognizer: NSGestureRecognizer) -> Bool {
        guard let host else { return false }
        // MapKit's own rule for its recognizers: no gesture starts on a callout,
        // the compass or a zoom button, and a pin may lie below one.
        let map: any NSGestureRecognizerDelegate = host.mapView
        guard map.gestureRecognizerShouldBegin?(recognizer) ?? true else { return false }
        return host.consumesTap(self.annotation)
    }

    /// Makes the map's own click and MapKit's selections fail once this recognizes:
    /// the one on a click, and the one 0.125 seconds into a press, with the button
    /// still down. That press also drags pins, so it waits only over one that
    /// consumes taps. The map's own long press doesn't wait.
    func gestureRecognizer(
        _ recognizer: NSGestureRecognizer, shouldBeRequiredToFailBy other: NSGestureRecognizer
    ) -> Bool {
        if other is NSClickGestureRecognizer { return true }
        guard other is NSPressGestureRecognizer, other.action != #selector(FlutterMapView.longTap),
              let host else { return false }
        return host.consumesTap(self.annotation)
    }
}
#endif
