import Foundation

/// A capture on its way from the watch to the iPhone, which adds the weather and place.
struct WatchCapture: Codable, Equatable, Identifiable {
    var id = UUID()
    var date: Date
    var latitude: Double
    var longitude: Double
    var altitude: Double?

    private static let key = "capture"
    /// Asks the iPhone for a moment's place and weather; the value is its ID, or empty for the newest.
    static let refreshKey = "refresh"

    var message: [String: Any] { (try? JSONEncoder().encode(self)).map { [Self.key: $0] } ?? [:] }

    init(date: Date, latitude: Double, longitude: Double, altitude: Double?) {
        (self.date, self.latitude, self.longitude, self.altitude) = (date, latitude, longitude, altitude)
    }

    init?(message: [String: Any]) {
        guard let data = message[Self.key] as? Data, let capture = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        self = capture
    }
}
