import CoreLocation
import WatchKit

/// Runs captures for the app's button, the Action button, Control Center and the watch face.
/// It lives outside the view so a press counts even while the screen is still waking up.
@MainActor @Observable
final class AppState {
    static let shared = AppState()

    private(set) var isCapturing = false
    private(set) var problem: String?
    @ObservationIgnored private var latest: (id: UUID, pressed: Date, saved: Bool)?

    /// Set by the buttons outside the app.
    var captureRequested: Bool {
        get { false }
        set { if newValue { capture(from: "button") } }
    }

    /// Each press is its own capture, unless one was just made. One that's stuck because the watch paused the app never blocks the next.
    @discardableResult
    func capture(from source: String) -> Task<Void, Never>? {
        let pressed = Date.now, id = UUID()
        // One press can arrive twice, and nobody wants two moments from the same few seconds.
        if let latest, isCapturing || latest.saved, pressed.timeIntervalSince(latest.pressed) < 3 {
            PressLog.add(pressed, source, "repeat")
            return nil
        }
        latest = (id, pressed, false)
        isCapturing = true
        problem = nil
        WKInterfaceDevice.current().play(.start)
        let keepAwake = KeepAwake()
        return Task {
            var outcome = "saved", trouble: String?
            do {
                let fix = try await LocationFix.current()
                // Paused for a while: the place may no longer be where the button was pressed.
                guard fix.timestamp.timeIntervalSince(pressed) < 60 else { throw CaptureError.noLocation }
                PhoneLink.shared.send(WatchCapture(date: pressed, latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude,
                                                   altitude: fix.verticalAccuracy > 0 ? fix.altitude : nil))
            } catch {
                trouble = error.localizedDescription
                outcome = "failed: \(error)"
            }
            PressLog.add(pressed, source, outcome)
            if latest?.id == id {
                isCapturing = false
                latest?.saved = trouble == nil
                problem = trouble
                WKInterfaceDevice.current().play(trouble == nil ? .success : .failure)
            }
            keepAwake.end()
        }
    }
}

/// Asks watchOS to let a capture finish after you lower your wrist.
private final class KeepAwake: Sendable {
    private let done = DispatchSemaphore(value: 0)
    init() {
        let done = done
        ProcessInfo.processInfo.performExpiringActivity(withReason: "Saving a moment") { expired in
            if expired { done.signal() } else { _ = done.wait(timeout: .now() + 20) }
        }
    }
    func end() { done.signal() }
}

/// The last few presses, to tell a press the app ignored from one that never reached it. Test builds only.
enum PressLog {
    static func add(_ pressed: Date, _ source: String, _ outcome: String) {
        #if DEBUG
        let line = "\(pressed.formatted(.iso8601)) \(source) \(outcome) +\(Int(Date.now.timeIntervalSince(pressed)))s"
        let log = UserDefaults.standard.stringArray(forKey: "presses") ?? []
        UserDefaults.standard.set(Array((log + [line]).suffix(30)), forKey: "presses")
        #endif
    }
}
