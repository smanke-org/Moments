import AppKit
import SwiftData

/// Everything an agent can do in Moments. Add a command here and the CLI, `help`, and the
/// MCP tools all get it. Each `run` is on the main actor and uses the store the window shows,
/// so the window updates live and changes sync like any other edit.
enum AgentCommands {
    static let all: [AgentCommand] = [
        AgentCommand(name: "status", summary: "Show the version, how many moments there are, iCloud's state and when Moments last refreshed.",
                     example: "moments status --json", readOnly: true) { _ in
            let context = try store()
            var result: JSONObject = ["app": AppInfo.name, "version": AppInfo.version,
                                      "moments": try context.fetchCount(FetchDescriptor<Moment>()), "iCloud": await CloudStatus.text()]
            if let date = SyncWatcher.shared.lastRefreshed { result["lastRefreshed"] = JSON.date(date) }
            return result
        },
        AgentCommand(name: "refresh", summary: "Check iCloud for changes made on other devices, now.", example: "moments refresh --json", readOnly: true) { _ in
            await SyncWatcher.shared.refresh()
            if let problem = SyncWatcher.shared.refreshProblem {
                SyncWatcher.shared.refreshProblem = nil
                throw AgentError.invalid(problem)
            }
            return ["refreshed": true, "moments": try store().fetchCount(FetchDescriptor<Moment>())] as JSONObject
        },
        AgentCommand(name: "list", summary: "List moments, newest first. Returns `moments` (id, date in UTC, place, weather, note, photos, sentToJournal), `total`, and `nextOffset` when there are more.",
                     params: [.init(name: "search", help: "words to look for in the place, note, weather or date"),
                              .init(name: "limit", kind: .integer, help: "at most this many (default 50, at most 500)"),
                              .init(name: "offset", kind: .integer, help: "skip this many, for the next page")],
                     example: "moments list --search coffee --limit 10 --json", readOnly: true) { args in
            let limit = try args.int("limit", default: 50), offset = try args.int("offset", default: 0)
            guard (1...500).contains(limit) else { throw AgentError.usage("--limit must be 1 to 500") }
            guard offset >= 0 else { throw AgentError.usage("--offset can't be negative") }
            let search = args.string("search") ?? ""
            let found = try everything().filter { search.isEmpty || $0.matches(search) }
            var result: JSONObject = ["moments": found.dropFirst(offset).prefix(limit).map(json), "total": found.count]
            if offset + limit < found.count { result["nextOffset"] = offset + limit }
            return result
        },
        AgentCommand(name: "show", summary: "Show one moment, with its coordinates and altitude.",
                     params: [id], example: "moments show 3f2a91bc --json", readOnly: true) { args in
            let moment = try find(args)
            var result = json(moment)
            result["latitude"] = moment.latitude
            result["longitude"] = moment.longitude
            if let altitude = moment.altitude { result["altitudeMeters"] = altitude }
            return result
        },
        AgentCommand(name: "update", summary: "Replace a moment's note, or change its place name. Syncs to your other devices.",
                     params: [id, .init(name: "note", help: "the whole new note; an empty one clears it"),
                              .init(name: "place", help: "the new place name, for this moment only")],
                     example: "moments update 3f2a91bc --note \"Lunch by the water\" --json") { args in
            let moment = try find(args)
            guard args.string("note") != nil || args.string("place") != nil else { throw AgentError.usage("give --note or --place") }
            if let note = args.string("note") { moment.note = note }
            if args.string("place") != nil { moment.placeName = try args.required("place") }
            try store().save()
            return json(moment)
        },
        AgentCommand(name: "delete", summary: "Delete a moment and its photos, here and on every device. Can't be undone.",
                     params: [id, .init(name: "yes", kind: .boolean, help: "really delete it")],
                     example: "moments delete 3f2a91bc --yes --json", destructive: true) { args in
            let moment = try find(args), shown = json(moment)
            guard args.confirmed else { return ["deleted": false, "wouldDelete": shown] as JSONObject }
            let context = try store()
            context.delete(moment)
            try context.save()
            return ["deleted": true, "moment": shown] as JSONObject
        },
        AgentCommand(name: "open", summary: "Open the Moments window, on a moment when given its id.",
                     params: [.init(name: "id", positional: true, help: "the moment's id, or its first characters")],
                     example: "moments open 3f2a91bc", readOnly: true) { args in
            if args.string("id") != nil { SyncWatcher.shared.selectedID = try find(args).id }
            MainWindow.shared.show()
            return ["opened": true]
        },
    ]

    private static let id = AgentCommand.Param(name: "id", required: true, positional: true, help: "the moment's id, or its first characters (see `moments list`)")

    @MainActor private static func store() throws -> ModelContext {
        guard let context = SyncWatcher.shared.container?.mainContext else { throw AgentError.busy("Moments is catching up with iCloud. Try again in a second") }
        return context
    }

    @MainActor private static func everything() throws -> [Moment] {
        try store().fetch(FetchDescriptor<Moment>(sortBy: [SortDescriptor(\.date, order: .reverse)]))
    }

    @MainActor private static func find(_ args: Args) throws -> Moment {
        let wanted = try args.required("id").lowercased()
        let found = try everything().filter { $0.id.uuidString.lowercased().hasPrefix(wanted) }
        guard let moment = found.first else { throw AgentError.notFound("no moment with id \(wanted). Run `moments list`") }
        guard found.count == 1 else { throw AgentError.usage("\(found.count) moments start with \(wanted). Give more of the id") }
        return moment
    }

    @MainActor private static func json(_ moment: Moment) -> JSONObject {
        var result: JSONObject = ["id": String(moment.id.uuidString.lowercased().prefix(8)), "date": JSON.date(moment.date), "place": moment.title,
                                  "note": moment.note, "photos": moment.pictures.count, "sentToJournal": moment.journaledAt != nil]
        if let weather = moment.weatherLine {
            result["weather"] = weather
            result["weatherSource"] = "Apple Weather, \(WeatherCredit.url.absoluteString)"
        }
        return result
    }
}
