import SwiftData
import SwiftUI

struct MomentListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Moment.date, order: .reverse) private var moments: [Moment]
    @State private var path: [Moment] = []
    @State private var isCapturing = false
    @State private var problem: String?
    @State private var showSettings = false
    @State private var app = AppState.shared

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(moments) { moment in
                    NavigationLink(value: moment) { MomentRow(moment: moment) }
                }
                .onDelete { offsets in
                    offsets.map { moments[$0] }.forEach(context.delete)
                    try? context.save()
                }
            }
            .overlay {
                if moments.isEmpty {
                    ContentUnavailableView("No Moments Yet", systemImage: "mappin.and.ellipse",
                                           description: Text("Tap Capture to save where you are and the weather."))
                }
            }
            .navigationTitle("Moments")
            .navigationDestination(for: Moment.self) { MomentDetailView(moment: $0) }
            .safeAreaInset(edge: .bottom) { captureButton }
            .toolbar { Button("Settings", systemImage: "gearshape") { showSettings = true } }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .onChange(of: app.captureRequested, initial: true) { _, requested in
                guard requested else { return }
                app.captureRequested = false
                showSettings = false
                capture()
            }
            .onChange(of: app.momentToOpen, initial: true) { _, moment in
                guard let moment else { return }
                app.momentToOpen = nil
                showSettings = false
                path = [moment]
            }
            .alert("Couldn't Capture", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK") {}
            } message: { Text(problem ?? "") }
        }
    }

    private func capture() {
        guard !isCapturing else { return }
        isCapturing = true
        Task {
            defer { isCapturing = false }
            do { path = [try await CaptureService.capture()] }
            catch { problem = error.localizedDescription }
        }
    }

    private var captureButton: some View {
        Button {
            capture()
        } label: {
            Label(isCapturing ? "Capturing…" : "Capture", systemImage: "mappin.and.ellipse")
                .font(.title3.bold())
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.glassProminent)
        .disabled(isCapturing)
        .padding()
    }
}

private struct MomentRow: View {
    let moment: Moment

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let image = moment.image(maxPixels: 200) {
                    image.resizable().scaledToFill()
                } else {
                    Image(systemName: moment.conditionSymbol ?? "mappin").font(.title2).foregroundStyle(.secondary)
                }
            }
            .frame(width: 52, height: 52)
            .clipShape(.rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(moment.title).font(.headline)
                Text(moment.date.formatted(date: .abbreviated, time: .shortened)).font(.subheadline).foregroundStyle(.secondary)
                if let weather = moment.weatherLine { Text(weather).font(.subheadline).foregroundStyle(.secondary) }
            }
        }
    }
}
