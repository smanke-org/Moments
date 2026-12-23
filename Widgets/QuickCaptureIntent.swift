import AppIntents

/// The action behind the Lock Screen and Control Center buttons. It's built into both the
/// app and the widget extension; because it opens the app, iOS runs it in the app.
struct QuickCaptureIntent: AppIntent {
    static let title: LocalizedStringResource = "Capture Now"
    static let description = IntentDescription("Opens Moments and captures where you are.")
    static let openAppWhenRun = true
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGETS
        AppState.shared.captureRequested = true
        #endif
        return .result()
    }
}
