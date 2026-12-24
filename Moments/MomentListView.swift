import SwiftData
import SwiftUI

struct MomentListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Moment.date, order: .reverse) private var moments: [Moment]
    @Environment(\.horizontalSizeClass) private var width
    @State private var selection: Moment?
    @State private var search = ""
    @State private var isCapturing = false
    @State private var problem: String?
    @State private var showSettings = false
    @State private var app = AppState.shared
    @State private var journal = JournalButton()
    @State private var sync = SyncWatcher.shared

    private var shown: [Moment] { search.isEmpty ? moments : moments.filter { $0.matches(search) } }

    private var days: [(day: Date, moments: [Moment])] {
        Dictionary(grouping: shown) { Calendar.current.startOfDay(for: $0.date) }
            .map { ($0.key, $0.value) }
            .sorted { $0.0 > $1.0 }
    }

    var body: some View {
        // Side by side on iPad; a narrow window or an iPhone shows one at a time.
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(days, id: \.day) { group in
                    Section {
                        ForEach(group.moments) { moment in
                            NavigationLink(value: moment) { MomentRow(moment: moment) }
                        }
                        .onDelete { delete($0.map { group.moments[$0] }) }
                    } header: { header(group.day, count: group.moments.count) }
                }
                if shown.contains(where: { $0.weatherLine != nil }) {
                    Section {} footer: { WeatherCreditLink().frame(maxWidth: .infinity) }
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Places, notes, weather, dates")
            .overlay {
                if moments.isEmpty {
                    ContentUnavailableView("No Moments Yet", systemImage: "mappin.and.ellipse",
                                           description: Text("Tap Capture to save where you are and the weather."))
                } else if shown.isEmpty { ContentUnavailableView.search(text: search) }
            }
            .navigationTitle("Moments")
            .navigationSplitViewColumnWidth(min: 300, ideal: 360, max: 440)
            .safeAreaInset(edge: .bottom) { captureButton }
            // Its own task: catching up can rebuild this list, which would cancel one tied to it.
            .refreshable { await Task { await SyncWatcher.shared.refresh() }.value }
            .toolbar {
                ToolbarItem {
                    Button { Task { await SyncWatcher.shared.refresh() } } label: {
                        if sync.isRefreshing { ProgressView() } else { Label("Refresh", systemImage: "arrow.clockwise") }
                    }
                    .disabled(sync.isRefreshing || isCapturing)
                    .accessibilityLabel("Refresh")
                }
                ToolbarItem { Button("Settings", systemImage: "gearshape") { showSettings = true } }
            }
            .alert("Couldn't Refresh", isPresented: Binding(get: { sync.refreshProblem != nil }, set: { if !$0 { sync.refreshProblem = nil } })) {
                Button("OK") {}
            } message: { Text(sync.refreshProblem ?? "") }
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
            .journalConfirmation(journal)
        } detail: {
            if let selection, !selection.isDeleted {
                NavigationStack { MomentDetailView(moment: selection) }.id(selection.id)
            } else {
                ContentUnavailableView("No Moment Selected", systemImage: "mappin.and.ellipse")
            }
        }
        // Refresh can rebuild this view; open the moment that was showing.
        .onAppear { if selection == nil { selection = moments.first { $0.id == sync.selectedID } } }
        .onChange(of: selection) { sync.selectedID = selection?.id }
        .onChange(of: moments, initial: true) { _, moments in
            if let selection, !moments.contains(selection) { self.selection = nil }
            if selection == nil, width == .regular { selection = moments.first }
        }
    }

    private func header(_ day: Date, count: Int) -> some View {
        HStack {
            Text(dayTitle(day))
            Spacer()
            // A search may hide some of the day's moments, and the entry would include them.
            if count > 1, search.isEmpty {
                Button("Add Day to Journal", systemImage: "square.and.pencil") { JournalEntry(day: day).map(journal.tapped) }
                    .labelStyle(.iconOnly)
            }
        }
    }

    private func dayTitle(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        let thisYear = Calendar.current.isDate(day, equalTo: .now, toGranularity: .year)
        return day.formatted(thisYear ? .dateTime.weekday(.wide).month(.wide).day() : .dateTime.month(.wide).day().year())
    }

    private func delete(_ doomed: [Moment]) {
        if let selection, doomed.contains(selection) { self.selection = nil }
        doomed.forEach(context.delete)
        try? context.save()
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
        .prominentButton()
        .disabled(isCapturing)
        .padding()
    }
}

private struct MomentRow: View {
    let moment: Moment

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let image = moment.cover?.image(maxPixels: 200) {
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
            if moment.journaledAt != nil {
                Spacer()
                Image(systemName: "book.closed.fill").font(.footnote).foregroundStyle(.secondary).accessibilityLabel("Sent to Journal")
            }
        }
    }
}
