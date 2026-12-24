import AppKit
import SwiftUI

// MARK: - Content

/// One page of Help.
struct HelpTopic: Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
    let blocks: [HelpBlock]

    static func == (a: HelpTopic, b: HelpTopic) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

@MainActor
enum HelpBlock {
    case text(String)
    case heading(String)
    /// Keys on the left, what they do on the right.
    case keys([(String, String)])
    case tip(String)

    var searchText: String {
        switch self {
        case .text(let s), .heading(let s), .tip(let s): Help.resolve(s)
        case .keys(let rows): rows.map { Help.resolve($0.0) + " " + Help.resolve($0.1) }.joined(separator: " ")
        }
    }
}

@MainActor
enum Help {
    /// Moments has no tokens to fill in yet; kept so pages read the same way as the other apps'.
    static func resolve(_ text: String) -> String { text }

    /// The page each Settings pane's ? button opens.
    static func topic(forSettingsTab tab: String) -> String {
        switch tab {
        case "Places": "places"
        case "Backup": "backup"
        case "Privacy": "privacy"
        default: "settings"
        }
    }

    static var topicIDs: String { topics.map(\.id).joined(separator: ", ") }

    static var topics: [HelpTopic] { [
        HelpTopic(id: "getting-started", title: "Getting Started", symbol: "sparkles", blocks: [
            .text("Moments saves where you are, the time and the weather in one tap, and helps you turn that into an entry in Apple's Journal. You capture on your iPhone, iPad, Apple Watch or Vision Pro; everything shows up here."),
            .text("Choose a moment on the left to see it. Add photos and notes whenever you like, by typing or with Speak a Note."),
            .heading("Finding a moment"),
            .text("Search looks through places, notes, weather and dates."),
            .text("Weather comes from \(WeatherCredit.mark) and other data sources, listed at \(WeatherCredit.url.absoluteString). Text you send to Journal includes that credit."),
            .heading("Keys"),
            .keys([("⌘R", "Refresh"), ("⌘0", "Open the Moments window"), ("⌘,", "Settings"), ("⌘?", "This help")]),
        ]),
        HelpTopic(id: "journal", title: "Adding to Journal", symbol: "book", blocks: [
            .text("Moments keeps the place, weather and photos until you have time to write. Send a moment to Journal when you're ready, then expand on it there."),
            .text("Add to Journal opens a new Journal entry with the moment's photos and text. Right-click a moment to add it with a map, or to add the whole day."),
            .tip("Journal doesn't tell Moments whether you kept the entry, so the book mark only means it was sent. Clear Journal Mark removes it."),
        ]),
        HelpTopic(id: "sync", title: "Refresh and iCloud", symbol: "arrow.clockwise.icloud", blocks: [
            .text("Moments sync through your own iCloud, and this Mac checks for changes while it's open. Refresh (⌘R, the button above the list, or the menu bar menu) checks right away."),
            .text("If something is still missing, open Moments on the device you captured on, so it can finish sending. A capture from your Apple Watch reaches iCloud through your iPhone."),
        ]),
        HelpTopic(id: "places", title: "Places", symbol: "mappin.and.ellipse", blocks: [
            .text("Give a place your own name with Rename Place, and anything captured there later uses it. Settings › Places lists the names you've given."),
        ]),
        HelpTopic(id: "backup", title: "Backup", symbol: "externaldrive", blocks: [
            .text("Settings › Backup saves your moments, photos and a readable text file to an ordinary folder, and brings moments back from one."),
        ]),
        HelpTopic(id: "settings", title: "Settings", symbol: "gearshape", blocks: [
            .text("Settings › General has the appearance (System, Light or Dark), opening at login, asking before quitting, and whether Moments shows in the Dock, the menu bar, both or neither. With neither, open Moments again from Applications or Spotlight to get its window back. Closing the window leaves Moments running, so it keeps up to date."),
            .heading("Settings sync"),
            .text("Turn on \"Sync settings with your other Macs\" to keep these choices the same on each Mac. iPhone, iPad and Vision Pro have their own switch for theirs."),
            .heading("Updates"),
            .text(updates),
        ]),
        HelpTopic(id: "privacy", title: "Privacy", symbol: "hand.raised", blocks: [
            .text("Your moments stay on your devices and in your own iCloud, where places, notes and weather are encrypted. Settings › Privacy has the full policy."),
        ]),
    ] }

    #if APPSTORE
    private static let updates = "The App Store keeps Moments up to date. What's New… in Settings › General shows the latest changes."
    #else
    private static let updates = "Moments checks for new versions as often as you choose. It can install them automatically (only while your Mac isn't in use), ask first, or never check. Check for Updates… is in the Moments menu."
    #endif
}

// MARK: - Window

@Observable
@MainActor
final class HelpState {
    var selection: String? = "getting-started"
    var query = ""
}

@MainActor
final class HelpWindow: NSObject, NSWindowDelegate {
    static let shared = HelpWindow()

    let state = HelpState()
    private(set) var window: NSWindow?

    /// Opens Help, on `topic` when given.
    func show(topic: String? = nil) {
        if let topic { state.query = ""; state.selection = topic }
        if window == nil {
            let hosting = NSHostingController(rootView: HelpView(state: state))
            hosting.sizingOptions = []
            let window = NSWindow(contentViewController: hosting)
            window.title = "\(AppInfo.name) Help"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            let screen = NSScreen.main?.visibleFrame.height ?? 800
            window.setContentSize(NSSize(width: 820, height: min(600, screen - 80)))
            window.contentMinSize = NSSize(width: 640, height: 400)
            window.isReleasedWhenClosed = false
            window.setFrameAutosaveName("MomentsHelp")
            window.delegate = self
            window.center()
            self.window = window
        }
        AppPresence.willShowWindow()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct HelpView: View {
    @Bindable var state: HelpState

    private var matches: [HelpTopic] {
        let query = state.query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return Help.topics }
        return Help.topics.filter { topic in
            topic.title.lowercased().contains(query) || topic.blocks.contains { $0.searchText.lowercased().contains(query) }
        }
    }

    var body: some View {
        NavigationSplitView {
            List(matches, selection: $state.selection) { topic in
                Label(topic.title, systemImage: topic.symbol).tag(topic.id)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210)
            .overlay {
                if matches.isEmpty { Text("No matches").foregroundStyle(.secondary) }
            }
        } detail: {
            if let topic = Help.topics.first(where: { $0.id == state.selection }) {
                HelpPage(topic: topic, query: state.query)
            } else {
                Text("Choose a topic").foregroundStyle(.secondary)
            }
        }
        .searchable(text: $state.query, placement: .sidebar, prompt: "Search Help")
        .onChange(of: state.query) {
            // Keep a matching topic on screen while searching.
            if let first = matches.first, !matches.contains(where: { $0.id == state.selection }) { state.selection = first.id }
        }
    }
}

struct HelpPage: View {
    let topic: HelpTopic
    let query: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Label(topic.title, systemImage: topic.symbol)
                    .font(.largeTitle.weight(.semibold))
                    .padding(.bottom, 4)
                ForEach(Array(topic.blocks.enumerated()), id: \.offset) { _, block in
                    view(for: block)
                }
            }
            .padding(28)
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
        }
    }

    @ViewBuilder
    private func view(for block: HelpBlock) -> some View {
        switch block {
        case .text(let s):
            Text(Help.resolve(s)).fixedSize(horizontal: false, vertical: true)
        case .heading(let s):
            Text(Help.resolve(s)).font(.title3.weight(.semibold)).padding(.top, 8)
        case .tip(let s):
            Label { Text(Help.resolve(s)).fixedSize(horizontal: false, vertical: true) } icon: {
                Image(systemName: "lightbulb").foregroundStyle(.yellow)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        case .keys(let rows):
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 8) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    let keys = Help.resolve(row.0), what = Help.resolve(row.1)
                    let hit = !query.isEmpty && (keys + " " + what).lowercased().contains(query.lowercased())
                    GridRow {
                        Text(keys)
                            .font(.body.monospaced().weight(.medium))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                            // The same key column width in every table on every page.
                            .frame(width: 210, alignment: .leading)
                        Text(what).fixedSize(horizontal: false, vertical: true)
                    }
                    .background(hit ? Color.yellow.opacity(0.25) : .clear)
                }
            }
        }
    }
}

/// The round "?" button macOS puts in the corner of settings panes.
struct HelpButton: NSViewRepresentable {
    let topic: String

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(title: "", target: context.coordinator, action: #selector(Coordinator.open))
        button.bezelStyle = .helpButton
        button.toolTip = "\(AppInfo.name) Help"
        button.setAccessibilityLabel("Help")
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) { context.coordinator.topic = topic }

    func makeCoordinator() -> Coordinator { Coordinator(topic: topic) }

    @MainActor
    final class Coordinator: NSObject {
        var topic: String
        init(topic: String) { self.topic = topic }
        @objc func open() { HelpWindow.shared.show(topic: topic) }
    }
}
