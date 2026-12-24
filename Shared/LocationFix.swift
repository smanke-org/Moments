import CoreLocation

enum CaptureError: LocalizedError {
    case locationDenied, noLocation

    var errorDescription: String? {
        switch self {
        case .locationDenied: "Moments isn't allowed to use your location. You can change that in Settings."
        case .noLocation: "Couldn't find your location. Try again in a moment."
        }
    }
}

@MainActor
enum LocationFix {
    /// Waits up to 12 seconds for a precise fix, then settles for the best one seen.
    static func current() async throws -> CLLocation {
        let manager = CLLocationManager()
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        let search = Task { () throws -> CLLocation? in
            var best: CLLocation?, older: CLLocation?
            do {
                for try await update in CLLocationUpdate.liveUpdates() {
                    if update.authorizationDenied || update.authorizationDeniedGlobally { throw CaptureError.locationDenied }
                    guard let fix = update.location else { continue }
                    let age = -fix.timestamp.timeIntervalSinceNow
                    guard age < 30 else {
                        // When you're sitting still, the system may only repeat its last fix, which is still right.
                        if age < (update.stationary ? 600 : 120) { older = fix }
                        continue
                    }
                    if best.map({ fix.horizontalAccuracy <= $0.horizontalAccuracy }) ?? true { best = fix }
                    if fix.horizontalAccuracy <= 25 { break }
                }
            } catch is CancellationError {}
            return best ?? older
        }
        let timeout = Task {
            // Don't count the time spent answering the permission prompt.
            while manager.authorizationStatus == .notDetermined { try await Task.sleep(for: .milliseconds(300)) }
            try await Task.sleep(for: .seconds(12))
            search.cancel()
        }
        defer { timeout.cancel() }
        guard let fix = try await search.value else { throw CaptureError.noLocation }
        return fix
    }
}
