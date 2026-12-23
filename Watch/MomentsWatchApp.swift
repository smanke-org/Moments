import SwiftUI

@main
struct MomentsWatchApp: App {
    init() { PhoneLink.shared.start() }

    var body: some Scene {
        WindowGroup {
            WatchCaptureView().onOpenURL { if $0.host() == "capture" { AppState.shared.captureRequested = true } }
        }
    }
}

/// Lets the Control Center button, the Action button and the watch face start a capture.
@MainActor @Observable
final class AppState {
    static let shared = AppState()
    var captureRequested = false
}

struct WatchCaptureView: View {
    @State private var link = PhoneLink.shared
    @State private var app = AppState.shared
    @State private var isCapturing = false
    @State private var problem: String?

    var body: some View {
        VStack(spacing: 10) {
            Button(action: capture) {
                VStack(spacing: 6) {
                    Image(systemName: "mappin.and.ellipse").font(.largeTitle)
                    Text(isCapturing ? "Capturing…" : "Capture").font(.headline)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.roundedRectangle(radius: 24))
            .disabled(isCapturing)
            status.font(.footnote).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.8).frame(minHeight: 44)
        }
        .navigationTitle("Moments")
        .onChange(of: app.captureRequested, initial: true) { _, requested in
            guard requested else { return }
            app.captureRequested = false
            capture()
        }
    }

    @ViewBuilder private var status: some View {
        if let problem { Text(problem).foregroundStyle(.orange) }
        else if isCapturing { Text("Finding where you are").foregroundStyle(.secondary) }
        else if let last = link.last {
            VStack(spacing: 1) {
                Text(last.title).bold()
                Text(last.detail).foregroundStyle(.secondary)
            }
        } else { Text("Saves the place, time and weather").foregroundStyle(.secondary) }
    }

    private func capture() {
        guard !isCapturing else { return }
        isCapturing = true
        problem = nil
        Task {
            defer { isCapturing = false }
            do {
                let fix = try await LocationFix.current()
                link.send(WatchCapture(date: .now, latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude,
                                       altitude: fix.verticalAccuracy > 0 ? fix.altitude : nil))
                WKInterfaceDevice.current().play(.success)
            } catch {
                problem = error.localizedDescription
                WKInterfaceDevice.current().play(.failure)
            }
        }
    }
}
