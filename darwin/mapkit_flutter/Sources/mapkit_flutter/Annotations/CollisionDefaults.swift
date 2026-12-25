import MapKit

/// How MapKit sets up a fresh view of each kind. Read from MapKit: the values
/// differ per kind and may change between OS versions.
@MainActor
struct CollisionDefaults {
    static let image = CollisionDefaults(MKAnnotationView(annotation: nil, reuseIdentifier: nil))
    static let marker = CollisionDefaults(MKMarkerAnnotationView(annotation: nil, reuseIdentifier: nil))

    let displayPriority: MKFeatureDisplayPriority
    let collisionMode: MKAnnotationView.CollisionMode

    private init(_ view: MKAnnotationView) {
        self.displayPriority = view.displayPriority
        self.collisionMode = view.collisionMode
    }

    static func of(_ view: MKAnnotationView) -> CollisionDefaults {
        view is MKMarkerAnnotationView ? .marker : .image
    }
}
