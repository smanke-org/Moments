import MapKit
import SwiftUI

let journalShortcutKey = "journalShortcut"
let defaultJournalShortcut = "Create Entry"
let journalUsesShortcutKey = "journalUsesShortcut"

extension View {
    @ViewBuilder func prominentButton() -> some View {
        #if os(visionOS)
        buttonStyle(.borderedProminent)
        #else
        buttonStyle(.glassProminent)
        #endif
    }

    func journalConfirmation(_ journal: JournalButton) -> some View { modifier(JournalConfirmation(journal: journal)) }
}

/// Opens the share sheet, where Journal is a choice. People who made a shortcut can use that
/// instead: it keeps the original date, and its Moments actions return the chosen entry for the next minute.
@MainActor @Observable
final class JournalButton {
    fileprivate var asking: JournalEntry?
    var sharing: JournalEntry?

    func tapped(_ entry: JournalEntry) {
        if entry.alreadySent == nil { send(entry) } else { asking = entry }
    }

    fileprivate func send(_ entry: JournalEntry) {
        try? Store.container.mainContext.save()
        guard UserDefaults.standard.bool(forKey: journalUsesShortcutKey) else { sharing = entry; return }
        JournalPick.choose(entry)
        let name = UserDefaults.standard.string(forKey: journalShortcutKey) ?? defaultJournalShortcut
        var url = URLComponents(string: "shortcuts://run-shortcut")!
        url.queryItems = [URLQueryItem(name: "name", value: name)]
        UIApplication.shared.open(url.url!)
    }
}

private struct JournalConfirmation: ViewModifier {
    @Bindable var journal: JournalButton

    func body(content: Content) -> some View {
        content.sheet(item: $journal.sharing) { entry in ShareSheet(items: entry.activityItems) { entry.markSent() } }
            .alert("Send to Journal Again?", isPresented: Binding(get: { journal.asking != nil }, set: { if !$0 { journal.asking = nil } }),
                      presenting: journal.asking) { entry in
            Button("Send Again") { journal.send(entry) }
            Button("Cancel", role: .cancel) {}
        } message: { entry in
            let when = entry.alreadySent?.formatted(date: .abbreviated, time: .shortened) ?? ""
            Text(entry.moments.count == 1 ? "You sent this moment on \(when). This makes another entry."
                                          : "At least one of these moments was already sent, most recently on \(when). This makes another entry.")
        }
    }
}

extension JournalEntry: Identifiable {
    /// Journal keeps photos or a place, never both, and drops the photos if it gets the two.
    var activityItems: [Any] {
        let images = photos.compactMap(UIImage.init)
        if !images.isEmpty { return [shareText] + images }
        let mapItem = MKMapItem(location: moments[0].location, address: nil)
        mapItem.name = moments[0].title
        return [shareText, mapItem]
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    let onJournal: () -> Void
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        sheet.completionWithItemsHandler = { activity, completed, _, _ in
            if completed, activity?.rawValue.localizedCaseInsensitiveContains("journal") == true { onJournal() }
        }
        return sheet
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
