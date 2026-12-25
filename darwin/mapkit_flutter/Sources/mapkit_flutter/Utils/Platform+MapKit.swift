import CoreLocation
import Foundation
import MapKit

// Bridging between the pigeon-generated `Platform*` wire types and their real
// MapKit/CoreGraphics counterparts. The wire types keep a `Platform` prefix so
// the generated Swift never shadows Apple symbols; these extensions are the
// single place the two vocabularies meet.

extension PlatformCoordinate {
    var clCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    static func from(_ coordinate: CLLocationCoordinate2D) -> PlatformCoordinate {
        PlatformCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }
}

extension PlatformCoordinateRegion {
    var mkRegion: MKCoordinateRegion {
        MKCoordinateRegion(
            center: center.clCoordinate,
            span: MKCoordinateSpan(
                latitudeDelta: span.latitudeDelta,
                longitudeDelta: span.longitudeDelta
            )
        )
    }

    /// The rows and columns the region covers. MapKit's flat world ends at
    /// 85.05113°, and a rect may cross the antimeridian.
    var mapRect: MKMapRect {
        let limit = 85.05113
        func y(_ latitude: Double) -> Double {
            MKMapPoint(CLLocationCoordinate2D(latitude: max(-limit, min(limit, latitude)), longitude: 0)).y
        }
        let top = y(center.latitude + span.latitudeDelta / 2)
        let bottom = y(center.latitude - span.latitudeDelta / 2)
        let width = MKMapSize.world.width * span.longitudeDelta / 360
        let middle = MKMapPoint(CLLocationCoordinate2D(latitude: 0, longitude: center.longitude)).x
        return MKMapRect(x: middle - width / 2, y: top, width: width, height: bottom - top)
    }

    static func from(_ region: MKCoordinateRegion) -> PlatformCoordinateRegion {
        PlatformCoordinateRegion(
            center: .from(region.center),
            span: PlatformCoordinateSpan(
                latitudeDelta: region.span.latitudeDelta,
                longitudeDelta: region.span.longitudeDelta
            )
        )
    }
}

extension PlatformEdgeInsets {
    var insets: PlatformInsets {
        PlatformInsets(top: top, left: left, bottom: bottom, right: right)
    }

    var isZero: Bool { top == 0 && left == 0 && bottom == 0 && right == 0 }
}

extension PlatformMapCamera {
    var mkCamera: MKMapCamera {
        MKMapCamera(
            lookingAtCenter: centerCoordinate.clCoordinate,
            fromDistance: distance,
            pitch: pitch,
            heading: heading
        )
    }

    static func from(_ camera: MKMapCamera) -> PlatformMapCamera {
        PlatformMapCamera(
            centerCoordinate: .from(camera.centerCoordinate),
            distance: camera.centerCoordinateDistance,
            heading: camera.heading,
            pitch: Double(camera.pitch)
        )
    }
}

extension PlatformLineCap {
    var cgLineCap: CGLineCap {
        switch self {
        case .butt: return .butt
        case .round: return .round
        case .square: return .square
        }
    }
}

extension PlatformLineJoin {
    var cgLineJoin: CGLineJoin {
        switch self {
        case .miter: return .miter
        case .round: return .round
        case .bevel: return .bevel
        }
    }
}

extension PlatformAnnotationViewCollisionMode {
    /// `nil` for `automatic`: MapKit's own mode for that kind of view.
    var mkMode: MKAnnotationView.CollisionMode? {
        switch self {
        case .automatic: return nil
        case .rectangle: return .rectangle
        case .circle: return .circle
        // Spelled out: a bare `.none` is `Optional.none` here.
        case .none: return MKAnnotationView.CollisionMode.none
        }
    }
}

#if os(iOS)
extension PlatformMapFeature {
    static func from(_ feature: MKMapFeatureAnnotation) -> PlatformMapFeature {
        make(
            featureType: feature.featureType,
            coordinate: feature.coordinate,
            title: (feature as MKAnnotation).title ?? nil,
            category: feature.pointOfInterestCategory)
    }

    static func make(
        featureType: MKMapFeatureAnnotation.FeatureType,
        coordinate: CLLocationCoordinate2D,
        title: String?,
        category: MKPointOfInterestCategory?
    ) -> PlatformMapFeature {
        let type: PlatformMapFeatureType
        switch featureType {
        case .pointOfInterest: type = .pointOfInterest
        case .territory: type = .territory
        case .physicalFeature: type = .physicalFeature
        @unknown default: type = .pointOfInterest
        }
        return PlatformMapFeature(
            featureType: type,
            coordinate: .from(coordinate),
            title: title,
            pointOfInterestCategory: category.flatMap(PlatformPointOfInterestCategory.init(mkCategory:)))
    }
}
#endif
