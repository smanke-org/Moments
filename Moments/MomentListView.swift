import SwiftData
import SwiftUI

struct MomentListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Moment.date, order: .reverse) private var moments: [Moment]
    @Environment(\.horizontalSizeClass) private var width
    @State private var selection: Moment?
    @State private var isCapturing = false
    @State private var problem: String?
    @State private var showSettings = false
    @State private var app = AppState.shared

    var body: some View {
        // Side by side on iPad; a narrow window or an iPhone shows one at a time.
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(moments) { moment in
                    NavigationLink(value: moment) { MomentRow(moment: moment) }
                }
                .onDelete { offsets in
                    let doomed = offsets.map { moments[$0] }
                    if let selection, doomed.contains(selection) { self.selection = nil }
                    doomed.forEach(context.delete)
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
            .navigationSplitViewColumnWidth(min: 300, ideal: 360, max: 440)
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
                selection = moment
            }
            .alert("Couldn't Capture", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK") {}
            } message: { Text(problem ?? "") }
        } detail: {
            if let selection, !selection.isDeleted {
                NavigationStack { MomentDetailView(moment: selection) }.id(selection.id)
            } else {
                ContentUnavailableView("No Moment Selected", systemImage: "mappin.and.ellipse")
            }
        }
        .onChange(of: moments, initial: true) { _, moments in
            if let selection, !moments.contains(selection) { self.selection = nil }
            if selection == nil, width == .regular { selection = moments.first }
        }
    }

    private func capture() {
        guard !isCapturing else { return }
        isCapturing = true
        Task {
            defer { isCapturing = false }
            do { selection = try await CaptureService.capture() }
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
