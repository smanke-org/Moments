import AppIntents

/// Listed in the Watch's Shortcuts app, so the Action button's Shortcut choice can run it.
struct CaptureHereIntent: AppIntent {
    static let title: LocalizedStringResource = "Capture Moment"
    static let description = IntentDescription("Saves where you are and the weather.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppState.shared.captureRequested = true
        return .result()
    }
}

struct CaptureShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CaptureHereIntent(),
                    phrases: ["Capture a moment in \(.applicationName)"],
                    shortTitle: "Capture Moment",
                    systemImageName: "mappin.and.ellipse")
    }
}
