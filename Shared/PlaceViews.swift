import SwiftData
import SwiftUI

/// Renames a moment's place, and optionally everything else there.
struct RenamePlaceView: View {
    @Environment(\.dismiss) private var dismiss
    let moment: Moment
    @State private var name = ""
    @State private var remember = true
    @State private var renameOthers = false
    @State private var others: [Moment] = []
    @State private var isLookingUp = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name, prompt: Text("Home, Work, Mom's house…")).focused($focused).onSubmit(save)
                }
                Section {
                    Toggle("Use for new moments here", isOn: $remember)
                    if !others.isEmpty { Toggle(others.count == 1 ? "Rename 1 other moment here" : "Rename \(others.count) other moments here", isOn: $renameOthers) }
                } footer: { Text("\u{201C}Here\u{201D} means within about 250 feet (75 meters).") }
                Section {
                    Button("Use the Name from Maps") {
                        isLookingUp = true
                        Task {
                            let found = await CaptureService.lookedUpName(for: moment.location)
                            isLookingUp = false
                            guard let found else { return }
                            name = found
                            remember = false
                        }
                    }
                    .disabled(isLookingUp)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Place Name")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(trimmed.isEmpty) }
            }
        }
        #if os(macOS)
        .frame(width: 420, height: 330)
        #else
        .presentationDetents([.medium, .large])
        #endif
        .onAppear {
            name = moment.placeName ?? ""
            others = PlaceNames.others(near: moment)
            focused = true
        }
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func save() {
        guard !trimmed.isEmpty else { return }
        moment.placeName = trimmed
        if renameOthers { others.forEach { $0.placeName = trimmed } }
        if remember { PlaceNames.remember(trimmed, at: moment.location) } else { PlaceNames.forget(at: moment.location) }
        try? Store.container.mainContext.save()
        dismiss()
    }
}

/// The names you've given places. Removing one doesn't rename moments you already have.
struct NamedPlacesSection: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \NamedPlace.name) private var places: [NamedPlace]

    var body: some View {
        Section {
            if places.isEmpty { Text("None yet").foregroundStyle(.secondary) }
            ForEach(places) { place in
                HStack {
                    Text(place.name)
                    Spacer()
                    Button("Remove", systemImage: "minus.circle") { context.delete(place); try? context.save() }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.red)
                }
            }
        } header: { Text("My Places") } footer: {
            Text("To name a place, open a moment there and choose Rename Place. Removing a name here doesn't change your moments.")
        }
    }
}

struct BackupSection: View {
    @State private var backup: URL?
    @State private var isMoving = false
    @State private var isRestoring = false
    @State private var message: String?

    var body: some View {
        Section {
            Button("Back Up…") {
                do { backup = try Backup.make(); isMoving = true } catch { message = error.localizedDescription }
            }
            .fileMover(isPresented: $isMoving, file: backup) { result in
                switch result {
                case .success: message = "Your backup is saved."
                case .failure(let error): message = error.localizedDescription
                }
            }
            Button("Restore…") { isRestoring = true }
                .fileImporter(isPresented: $isRestoring, allowedContentTypes: [.folder]) { result in
                    do {
                        let (added, present) = try Backup.restore(from: try result.get())
                        message = "Added \(added) \(added == 1 ? "moment" : "moments"). \(present) already here."
                    } catch { message = error.localizedDescription }
                }
        } header: { Text("Backup") } footer: {
            Text("A backup is a folder with your moments and photos, not encrypted. Restoring adds what's missing and never changes or removes a moment you have.")
        }
        .alert("Backup", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") {}
        } message: { Text(message ?? "") }
    }
}
