import CoreLocation
import SwiftData

/// Names you gave to places. A name covers everything within a short walk of where you set it.
@MainActor
enum PlaceNames {
    static let reachMeters = 75.0

    static func near(_ location: CLLocation) -> NamedPlace? {
        let places = (try? Store.container.mainContext.fetch(FetchDescriptor<NamedPlace>())) ?? []
        return places.map { ($0, location.distance(from: $0.location)) }
            .filter { $0.1 <= reachMeters }
            .min { $0.1 < $1.1 }?.0
    }

    /// Other moments at the same place that show a different name.
    static func others(near moment: Moment) -> [Moment] {
        let all = (try? Store.container.mainContext.fetch(FetchDescriptor<Moment>())) ?? []
        return all.filter { $0.id != moment.id && moment.location.distance(from: $0.location) <= reachMeters }
    }

    static func remember(_ name: String, at location: CLLocation) {
        if let known = near(location) {
            known.name = name
            known.changed = .now
        } else {
            Store.container.mainContext.insert(NamedPlace(name: name, coordinate: location.coordinate))
        }
    }

    static func forget(at location: CLLocation) {
        if let known = near(location) { Store.container.mainContext.delete(known) }
    }
}
