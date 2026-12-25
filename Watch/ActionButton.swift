import AppIntents
import HealthKit
import SwiftUI

/// Lists Moments under Settings > Action Button > Workout, the only choice there open to an app like this.
/// watchOS requires a workout session for it, so each press runs one for the few seconds a capture takes.
/// Nothing is collected and no workout is saved.
struct CaptureWorkoutIntent: StartWorkoutIntent {
    static let title: LocalizedStringResource = "Capture Moment"
    static var suggestedWorkouts: [CaptureWorkoutIntent] { [CaptureWorkoutIntent()] }

    @Parameter(title: "Action")
    var workoutStyle: CaptureStyle

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "Capture Moment", subtitle: "Place, time and weather") }

    init() { workoutStyle = .capture }

    @MainActor
    func perform() async throws -> some IntentResult {
        ActionButton.shared.press()
        return .result()
    }
}

enum CaptureStyle: String, AppEnum {
    case capture
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Action"
    static let caseDisplayRepresentations: [CaptureStyle: DisplayRepresentation] =
        [.capture: DisplayRepresentation(title: "Capture Moment", subtitle: "Place, time and weather")]
}

@MainActor @Observable
final class ActionButton {
    static let shared = ActionButton()

    /// Until Health access has been asked for, a press only opens the app.
    private(set) var needsSetup = HKHealthStore.isHealthDataAvailable()
        && HKHealthStore().authorizationStatus(for: .workoutType()) == .notDetermined

    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private var session: HKWorkoutSession?

    #if DEBUG
    /// `-demo` or `-demoEmpty`: as it looks once the Action button is set up.
    func showDemo() { needsSetup = false }
    #endif

    func setUp() async {
        try? await store.requestAuthorization(toShare: [.workoutType()], read: [])
        needsSetup = store.authorizationStatus(for: .workoutType()) == .notDetermined
    }

    func press() {
        if session == nil {
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = .other
            configuration.locationType = .unknown
            // Without a session the capture still runs; watchOS just shows its own message.
            do {
                session = try HKWorkoutSession(healthStore: store, configuration: configuration)
                session?.startActivity(with: .now)
            } catch { PressLog.add(.now, "workout", "no session: \(error)") }
        }
        let started = session
        let capture = AppState.shared.capture(from: "workout")
        Task {
            await capture?.value
            // Time for the iPhone to answer before the app may be paused.
            try? await Task.sleep(for: .seconds(2))
            guard !AppState.shared.isCapturing, let started, session === started else { return }
            started.end()
            session = nil
        }
    }
}
