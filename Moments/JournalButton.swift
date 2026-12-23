import SwiftUI

let journalShortcutKey = "journalShortcut"
let defaultJournalShortcut = "Create Entry"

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

/// Journal's action is only reachable through Shortcuts, so this runs the user's shortcut,
/// whose Moments actions return the chosen entry for the next minute.
@MainActor @Observable
final class JournalButton {
    fileprivate var asking: JournalEntry?

    func tapped(_ entry: JournalEntry) {
        if entry.alreadySent == nil { send(entry) } else { asking = entry }
    }

    fileprivate func send(_ entry: JournalEntry) {
        try? Store.container.mainContext.save()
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
        content.alert("Send to Journal Again?", isPresented: Binding(get: { journal.asking != nil }, set: { if !$0 { journal.asking = nil } }),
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
