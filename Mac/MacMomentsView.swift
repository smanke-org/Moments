import SwiftData
import SwiftUI

struct MacMomentsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Moment.date, order: .reverse) private var moments: [Moment]
    @State private var selection: Moment?
    @State private var search = ""
    @State private var toDelete: Moment?

    private var shown: [Moment] {
        guard !search.isEmpty else { return moments }
        return moments.filter { "\($0.title) \($0.note) \($0.condition ?? "")".localizedStandardContains(search) }
    }

    private var months: [(month: Date, moments: [Moment])] {
        Dictionary(grouping: shown) { Calendar.current.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
            .map { ($0.key, $0.value) }
            .sorted { $0.0 > $1.0 }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(months, id: \.month) { group in
                    Section(group.month.formatted(.dateTime.month(.wide).year())) {
                        ForEach(group.moments) { moment in
                            MacMomentRow(moment: moment)
                                .tag(moment)
                                .contextMenu {
                                    Button("Add to Journal") { JournalShare.add(moment) }
                                    if moment.photo != nil {
                                        Button("Add to Journal with Map") { JournalShare.add(moment, withMap: true) }
                                    }
                                    Button("Copy Text") { JournalShare.copy(moment) }
                                    Divider()
                                    Button("Delete…", role: .destructive) { toDelete = moment }
                                }
                        }
                    }
                }
            }
            .onDeleteCommand { toDelete = selection }
            .searchable(text: $search, placement: .sidebar, prompt: "Places, notes, weather")
            .navigationSplitViewColumnWidth(min: 240, ideal: 290)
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
            if let selection, !moments.contains(selection) { self.selection = nil }
            if selection == nil { selection = moments.first }
        }
        .confirmationDialog("Delete This Moment?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                            presenting: toDelete) { moment in
            Button("Delete", role: .destructive) {
                if selection == moment { selection = nil }
                context.delete(moment)
                try? context.save()
            }
        } message: { _ in Text("It's also removed from your iPhone. Journal entries aren't affected.") }
    }
}

private struct MacMomentRow: View {
    let moment: Moment

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let image = moment.image(maxPixels: 120) { image.resizable().scaledToFill() }
                else { Image(systemName: moment.conditionSymbol ?? "mappin").font(.title3).foregroundStyle(.secondary) }
            }
            .frame(width: 40, height: 40)
            .clipShape(.rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(moment.title).fontWeight(.medium).lineLimit(1)
                Text(moment.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                if let weather = moment.weatherLine { Text(weather).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
        }
        .padding(.vertical, 2)
    }
}
