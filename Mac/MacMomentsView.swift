import SwiftData
import SwiftUI

struct MacMomentsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Moment.date, order: .reverse) private var moments: [Moment]
    @State private var sync = SyncWatcher.shared
    @State private var toDelete: Moment?
    @State private var toRename: Moment?

    private var search: String { sync.search }
    private var selection: Moment? { moments.first { $0.id == sync.selectedID } }

    private var shown: [Moment] {
        guard !search.isEmpty else { return moments }
        return moments.filter { $0.matches(search) }
    }

    private var months: [(month: Date, moments: [Moment])] {
        Dictionary(grouping: shown) { Calendar.current.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
            .map { ($0.key, $0.value) }
            .sorted { $0.0 > $1.0 }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $sync.selectedID) {
                ForEach(months, id: \.month) { group in
                    Section(group.month.formatted(.dateTime.month(.wide).year())) {
                        ForEach(group.moments, id: \.id) { moment in
                            MacMomentRow(moment: moment)
                                .tag(moment.id)
                                .contextMenu {
                                    Button("Add to Journal") { JournalShare.add(JournalEntry(moment)) }
                                    if moment.photo != nil {
                                        Button("Add to Journal with Map") { JournalShare.add(JournalEntry(moment), withMap: true) }
                                    }
                                    if let day = wholeDay(of: moment) {
                                        Button("Add Whole Day to Journal (\(day.moments.count) Moments)") { JournalShare.add(day) }
                                    }
                                    Button("Copy Text") { JournalShare.copy(moment) }
                                    Button("Rename Place…") { toRename = moment }
                                    if moment.journaledAt != nil { Button("Clear Journal Mark") { moment.journaledAt = nil } }
                                    Divider()
                                    Button("Delete…", role: .destructive) { toDelete = moment }
                                }
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if shown.contains(where: { $0.weatherLine != nil }) {
                    // Solid behind it, so moments scrolling past don't show through.
                    WeatherCreditLink().padding(.vertical, 8).frame(maxWidth: .infinity).background(.bar)
                }
            }
            .onDeleteCommand { toDelete = selection }
            .searchable(text: $sync.search, placement: .sidebar, prompt: "Places, notes, weather, dates")
            .navigationSplitViewColumnWidth(min: 240, ideal: 290)
            .toolbar {
                ToolbarItem {
                    Button { Task { await sync.refresh() } } label: {
                        if sync.isRefreshing { ProgressView().controlSize(.small) } else { Label("Refresh", systemImage: "arrow.clockwise") }
                    }
                    .disabled(sync.isRefreshing)
                    .help("Check iCloud for changes now (⌘R)")
                }
            }
            .overlay {
                if moments.isEmpty {
                    ContentUnavailableView("No Moments Yet", systemImage: "mappin.and.ellipse",
                                           description: Text("Capture one on your iPhone and it appears here."))
                } else if shown.isEmpty { ContentUnavailableView.search(text: search) }
            }
        } detail: {
            if let selection { MacMomentDetail(moment: selection).id(selection.id) }
            else { ContentUnavailableView("Select a Moment", systemImage: "mappin.and.ellipse") }
        }
        .onChange(of: moments, initial: true) {
            if selection == nil { sync.selectedID = moments.first?.id }
        }
        .alert("Couldn't Refresh", isPresented: Binding(get: { sync.refreshProblem != nil }, set: { if !$0 { sync.refreshProblem = nil } })) {
            Button("OK") {}
        } message: { Text(sync.refreshProblem ?? "") }
        .sheet(item: $toRename) { RenamePlaceView(moment: $0) }
        .confirmationDialog("Delete This Moment?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                            presenting: toDelete) { moment in
            Button("Delete", role: .destructive) {
                context.delete(moment)
                try? context.save()
            }
        } message: { _ in Text("It's also removed from your other devices. Journal entries aren't affected.") }
    }
}

/// The moment's day as one entry, when there's more than one moment in it.
@MainActor
func wholeDay(of moment: Moment) -> JournalEntry? {
    JournalEntry(day: moment.date).flatMap { $0.moments.count > 1 ? $0 : nil }
}

private struct MacMomentRow: View {
    let moment: Moment

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let image = moment.cover?.image(maxPixels: 120) { image.resizable().scaledToFill() }
                else { Image(systemName: moment.conditionSymbol ?? "mappin").font(.title3).foregroundStyle(.secondary) }
            }
            .frame(width: 40, height: 40)
            .clipShape(.rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(moment.title).fontWeight(.medium).lineLimit(1)
                Text(moment.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                if let weather = moment.weatherLine { Text(weather).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            if moment.journaledAt != nil {
                Spacer()
                Image(systemName: "book.closed.fill").font(.caption).foregroundStyle(.secondary).help("Sent to Journal").accessibilityLabel("Sent to Journal")
            }
        }
        .padding(.vertical, 2)
    }
}
